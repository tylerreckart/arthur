#include "intercom/fast_path.hpp"
#include "intercom/briefing.hpp"
#include "intercom/clock.hpp"
#include "intercom/surface.hpp"
#include "intercom/util.hpp"

#include <iostream>
#include <string_view>

namespace intercom {
namespace {

bool eq(std::string_view a, std::initializer_list<const char*> opts) {
  for (const char* o : opts) {
    if (a == o) return true;
  }
  return false;
}

bool social_folded(std::string_view t) {
  if (t.empty()) return true;
  return eq(t, {"good morning", "morning", "good afternoon", "afternoon",
                "good evening", "evening", "good night", "goodnight", "goodbye",
                "bye", "see you", "farewell", "hello", "hi", "hey", "ping",
                "hello there", "hi there", "hey there", "how are you",
                "how are you doing", "hows it going", "how is it going",
                "you alright", "you all right", "thanks", "thank you", "cheers",
                "ta", "status", "are you there", "you there", "you around"});
}

bool clock_folded(std::string_view t) {
  return eq(t, {"time", "the time", "what time", "what time is it",
                "whats the time", "what is the time", "current time",
                "date", "the date", "what date", "whats the date",
                "what is the date", "whats today", "what is today",
                "what day is it", "whats the day", "what day"});
}

}  // namespace

bool is_social_turn(std::string_view transcript) {
  return social_folded(fold_phatic(transcript));
}

bool is_clock_query(std::string_view transcript) {
  return clock_folded(fold_phatic(transcript));
}

bool withholds_fillers(std::string_view transcript) {
  // Social, clock, and home turns answer in well under a second; an ack
  // there would step on the reply. Briefing-shaped queries are NOT
  // withheld: they only reach the filler loop when the fast path has no
  // data, and that model path takes seconds — the dead air needs the ack.
  if (is_social_turn(transcript) || is_clock_query(transcript) ||
      parse_home_intent(transcript).has_value()) {
    return true;
  }
  return false;
}

FastPath::FastPath(bool enabled) : enabled_(enabled) {}

FastPath::FastPath(bool enabled, HomeConfig home, std::shared_ptr<HomeClient> home_client,
                   std::shared_ptr<WeatherClient> weather_client,
                   std::shared_ptr<NewsClient> news_client,
                   std::shared_ptr<MarketsClient> markets_client)
    : enabled_(enabled),
      home_(std::move(home)),
      home_client_(std::move(home_client)),
      weather_client_(std::move(weather_client)),
      news_client_(std::move(news_client)),
      markets_client_(std::move(markets_client)) {}

std::optional<FastPathResult> FastPath::try_handle(const std::string& transcript) const {
  if (!enabled_) return std::nullopt;
  const std::string raw = to_lower(trim(transcript));
  if (raw.empty()) return std::nullopt;

  if (raw.rfind("echo ", 0) == 0) {
    return FastPathResult{trim(transcript.substr(5)), "echo"};
  }

  if (is_clock_query(transcript)) {
    const std::string t = fold_phatic(transcript);
    if (t.find("date") != std::string::npos || t.find("day") != std::string::npos ||
        t.find("today") != std::string::npos) {
      return FastPathResult{spoken_date_now(), "clock"};
    }
    return FastPathResult{spoken_time_now(), "clock"};
  }

  // Social turns belong to the same constitutional voice as the rest of the
  // conversation. Hard-coded greetings and courtesies created a second,
  // more scripted persona and were invisible to Arbiter's history.
  if (is_social_turn(transcript)) return std::nullopt;

  const std::string t = fold_phatic(transcript);

  if (auto intent = parse_home_intent(transcript)) {
    if (intent->kind == HomeIntentKind::Weather && !intent->place.empty()) {
      if (!weather_client_) return std::nullopt;
      std::string err;
      auto extracted = weather_client_->lookup_place(intent->place, &err);
      if (!extracted.ok) {
        std::cerr << "intercom weather: " << (err.empty() ? "failed" : err) << std::endl;
        return std::nullopt;
      }
      FastPathResult result{std::move(extracted.spoken), "weather"};
      result.surface = surface_to_json(extracted.surface);
      return result;
    }
    const bool ha_ready = home_client_ && home_client_->configured();
    if (!ha_ready) return std::nullopt;
    if (intent->kind == HomeIntentKind::Timer && intent->timer_seconds <= 0) {
      if (home_.timer_entity.empty()) return std::nullopt;
      return FastPathResult{"How long, sir?", home_intent_kind_name(intent->kind)};
    }
    if (intent->kind == HomeIntentKind::ClimateSet && intent->temperature <= 0) {
      if (home_.climate_entity.empty()) return std::nullopt;
      return FastPathResult{"What temperature, sir?",
                            home_intent_kind_name(intent->kind)};
    }
    if (intent->kind == HomeIntentKind::SceneActivate && home_.scenes.empty()) {
      return std::nullopt;
    }
    if ((intent->kind == HomeIntentKind::LockLock ||
         intent->kind == HomeIntentKind::LockUnlock) &&
        home_.locks.empty()) {
      return std::nullopt;
    }
    if (intent->kind == HomeIntentKind::ClimateSet &&
        home_.climate_entity.empty()) {
      return std::nullopt;
    }
    std::string err;
    HomeAction action = home_client_->run(*intent, &err);
    if (action.reply.empty()) {
      std::cerr << "intercom home: " << (err.empty() ? "failed" : err) << std::endl;
      FastPathResult failed{
          "I couldn't do that, sir.", home_intent_kind_name(intent->kind)};
      failed.context_valid = false;
      return failed;
    }
    FastPathResult result{std::move(action.reply), home_intent_kind_name(intent->kind)};
    if (action.surface.is_object()) {
      result.surface = std::move(action.surface);
    }
    return result;
  }

  if (auto briefing = parse_briefing_intent(transcript)) {
    if (briefing->confidence == BriefingConfidence::High) {
      if (briefing->kind == BriefingKind::News) {
        if (!news_client_) return std::nullopt;
        std::string err;
        auto extracted = news_client_->fetch(briefing->topic, &err);
        if (!extracted.ok) {
          std::cerr << "intercom news: " << (err.empty() ? "failed" : err) << std::endl;
          return std::nullopt;
        }
        FastPathResult result{std::move(extracted.spoken), "news"};
        result.surface = surface_to_json(extracted.surface);
        return result;
      }
      if (briefing->kind == BriefingKind::Markets) {
        if (!markets_client_) return std::nullopt;
        std::string err;
        auto extracted = markets_client_->fetch(briefing->symbols, &err);
        if (!extracted.ok) {
          std::cerr << "intercom markets: " << (err.empty() ? "failed" : err)
                    << std::endl;
          return std::nullopt;
        }
        FastPathResult result{std::move(extracted.spoken), "markets"};
        result.surface = surface_to_json(extracted.surface);
        return result;
      }
    }
  }

  return std::nullopt;
}

}  // namespace intercom
