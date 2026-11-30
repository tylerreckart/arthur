#include "intercom/home.hpp"

#include <iostream>
#include <string>

namespace {

int g_fails = 0;

void expect(bool cond, const char* expr, const char* file, int line) {
  if (!cond) {
    std::cerr << "FAIL " << file << ":" << line << " " << expr << "\n";
    ++g_fails;
  }
}

#define CHECK(cond) expect((cond), #cond, __FILE__, __LINE__)

}  // namespace

int main() {
  auto timer = intercom::parse_home_intent("set a timer for 5 minutes");
  CHECK(timer.has_value());
  if (timer) {
    CHECK(timer->kind == intercom::HomeIntentKind::Timer);
    CHECK(timer->timer_seconds == 300);
  }

  auto half = intercom::parse_home_intent("set a timer for half an hour");
  CHECK(half.has_value());
  if (half) CHECK(half->timer_seconds == 1800);

  CHECK(!intercom::parse_home_intent("remind me in twenty five minutes").has_value());
  CHECK(!intercom::parse_home_intent("remind me tomorrow to call the dentist").has_value());
  CHECK(!intercom::parse_home_intent("remind me in a minute to take the pie out").has_value());
  CHECK(intercom::parse_duration_seconds("twenty five minutes") == 1500);

  auto bare = intercom::parse_home_intent("set a timer");
  CHECK(bare.has_value());
  if (bare) {
    CHECK(bare->kind == intercom::HomeIntentKind::Timer);
    CHECK(bare->timer_seconds == 0);
  }
  CHECK(intercom::parse_duration_seconds("five minutes") == 300);
  CHECK(intercom::parse_duration_seconds("half an hour") == 1800);
  CHECK(intercom::parse_duration_seconds("sometime later") == 0);

  auto kitchen = intercom::parse_home_intent("turn on the kitchen lights");
  CHECK(kitchen.has_value());
  if (kitchen) {
    CHECK(kitchen->kind == intercom::HomeIntentKind::LightOn);
    CHECK(kitchen->room == "kitchen");
  }

  auto off = intercom::parse_home_intent("turn off the lights");
  CHECK(off.has_value());
  if (off) CHECK(off->kind == intercom::HomeIntentKind::LightOff);

  auto toggle = intercom::parse_home_intent("toggle the bedroom lights");
  CHECK(toggle.has_value());
  if (toggle) {
    CHECK(toggle->kind == intercom::HomeIntentKind::LightToggle);
    CHECK(toggle->room == "bedroom");
  }

  auto living = intercom::parse_home_intent("switch off the living room lights");
  CHECK(living.has_value());
  if (living) {
    CHECK(living->kind == intercom::HomeIntentKind::LightOff);
    CHECK(living->room == "living room");
  }

  auto weather = intercom::parse_home_intent("what's the weather");
  CHECK(weather.has_value());
  if (weather) {
    CHECK(weather->kind == intercom::HomeIntentKind::Weather);
    CHECK(weather->place.empty());
  }

  auto tokyo = intercom::parse_home_intent("what's the weather in Tokyo");
  CHECK(tokyo.has_value());
  if (tokyo) {
    CHECK(tokyo->kind == intercom::HomeIntentKind::Weather);
    CHECK(tokyo->place == "tokyo");
  }

  auto nyc = intercom::parse_home_intent("forecast for New York today");
  CHECK(nyc.has_value());
  if (nyc) {
    CHECK(nyc->place == "new york");
  }

  auto rain = intercom::parse_home_intent("is it going to rain in Chicago");
  CHECK(rain.has_value());
  if (rain) CHECK(rain->place == "chicago");

  CHECK(intercom::extract_weather_place("what's the weather in Tokyo") == "tokyo");
  CHECK(intercom::extract_weather_place("weather in San Francisco tonight") ==
        "san francisco");
  CHECK(intercom::extract_weather_place("what's the weather in the morning").empty());
  CHECK(intercom::extract_weather_place("forecast for today").empty());
  CHECK(intercom::extract_weather_place("what's the weather").empty());

  CHECK(!intercom::parse_home_intent("hello").has_value());
  CHECK(!intercom::parse_home_intent("what time is it").has_value());
  CHECK(!intercom::parse_home_intent("news about the weather").has_value());
  CHECK(!intercom::parse_home_intent("what's in the news").has_value());

  auto up = intercom::parse_home_intent("turn the volume up");
  CHECK(up.has_value());
  if (up) CHECK(up->kind == intercom::HomeIntentKind::VolumeUp);

  auto down = intercom::parse_home_intent("volume down");
  CHECK(down.has_value());
  if (down) CHECK(down->kind == intercom::HomeIntentKind::VolumeDown);

  auto quieter = intercom::parse_home_intent("quieter");
  CHECK(quieter.has_value());
  if (quieter) CHECK(quieter->kind == intercom::HomeIntentKind::VolumeDown);

  auto alarm = intercom::parse_home_intent("what's my next alarm");
  CHECK(alarm.has_value());
  if (alarm) CHECK(alarm->kind == intercom::HomeIntentKind::NextAlarm);

  auto scene = intercom::parse_home_intent("activate movie scene");
  CHECK(scene.has_value());
  if (scene) {
    CHECK(scene->kind == intercom::HomeIntentKind::SceneActivate);
    CHECK(scene->target == "movie");
  }

  auto scene_the = intercom::parse_home_intent("activate the goodnight scene");
  CHECK(scene_the.has_value());
  if (scene_the) {
    CHECK(scene_the->kind == intercom::HomeIntentKind::SceneActivate);
    CHECK(scene_the->target == "goodnight");
  }

  auto scene_run = intercom::parse_home_intent("run scene movie");
  CHECK(scene_run.has_value());
  if (scene_run) {
    CHECK(scene_run->kind == intercom::HomeIntentKind::SceneActivate);
    CHECK(scene_run->target == "movie");
  }

  CHECK(!intercom::parse_home_intent("what is a scene").has_value());

  auto climate = intercom::parse_home_intent("set the thermostat to 70");
  CHECK(climate.has_value());
  if (climate) {
    CHECK(climate->kind == intercom::HomeIntentKind::ClimateSet);
    CHECK(climate->temperature == 70);
  }

  auto climate_words =
      intercom::parse_home_intent("set the thermostat to seventy two");
  CHECK(climate_words.has_value());
  if (climate_words) {
    CHECK(climate_words->kind == intercom::HomeIntentKind::ClimateSet);
    CHECK(climate_words->temperature == 72);
  }

  auto climate_temp =
      intercom::parse_home_intent("set the temperature to 68 degrees");
  CHECK(climate_temp.has_value());
  if (climate_temp) {
    CHECK(climate_temp->kind == intercom::HomeIntentKind::ClimateSet);
    CHECK(climate_temp->temperature == 68);
  }

  auto climate_bare = intercom::parse_home_intent("set the thermostat");
  CHECK(climate_bare.has_value());
  if (climate_bare) {
    CHECK(climate_bare->kind == intercom::HomeIntentKind::ClimateSet);
    CHECK(climate_bare->temperature == 0);
  }

  auto weather_temp = intercom::parse_home_intent("what's the temperature");
  CHECK(weather_temp.has_value());
  if (weather_temp) CHECK(weather_temp->kind == intercom::HomeIntentKind::Weather);

  auto lock = intercom::parse_home_intent("lock the front door");
  CHECK(lock.has_value());
  if (lock) {
    CHECK(lock->kind == intercom::HomeIntentKind::LockLock);
    CHECK(lock->target == "front door");
  }

  auto unlock = intercom::parse_home_intent("unlock the back door");
  CHECK(unlock.has_value());
  if (unlock) {
    CHECK(unlock->kind == intercom::HomeIntentKind::LockUnlock);
    CHECK(unlock->target == "back door");
  }

  auto lock_bare = intercom::parse_home_intent("lock front door");
  CHECK(lock_bare.has_value());
  if (lock_bare) {
    CHECK(lock_bare->kind == intercom::HomeIntentKind::LockLock);
    CHECK(lock_bare->target == "front door");
  }

  CHECK(std::string(intercom::home_intent_kind_name(
            intercom::HomeIntentKind::SceneActivate)) == "scene");
  CHECK(std::string(intercom::home_intent_kind_name(
            intercom::HomeIntentKind::ClimateSet)) == "climate");
  CHECK(std::string(intercom::home_intent_kind_name(
            intercom::HomeIntentKind::LockLock)) == "lock");
  CHECK(std::string(intercom::home_intent_kind_name(
            intercom::HomeIntentKind::LockUnlock)) == "unlock");

  CHECK(intercom::spoken_duration(300) == "five minutes");
  CHECK(intercom::spoken_duration(60) == "one minute");
  CHECK(intercom::spoken_duration(3600) == "one hour");
  CHECK(intercom::spoken_number(12) == "twelve");
  CHECK(intercom::spoken_number(21) == "twenty one");
  CHECK(intercom::spoken_number(230) == "two hundred and thirty");
  CHECK(intercom::spoken_number(5712) == "five thousand seven hundred and twelve");
  CHECK(intercom::spoken_number(1001) == "one thousand and one");

  CHECK(std::string(intercom::home_intent_kind_name(intercom::HomeIntentKind::Timer)) ==
        "timer");

  if (g_fails != 0) {
    std::cerr << g_fails << " failure(s)\n";
    return 1;
  }
  std::cout << "test_home_intent ok\n";
  return 0;
}
