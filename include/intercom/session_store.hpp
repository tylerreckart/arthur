#pragma once

#include <cstdint>
#include <mutex>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

struct sqlite3;

namespace intercom {

struct DeviceSession {
  std::string device_id;
  std::int64_t conversation_id = 0;
  std::string last_turn_id;
  std::string last_user;
  std::string last_spoken;
  std::string last_fast_path_kind;
  std::string last_fast_path_request;
  // Compact news/markets lists from the latest cards, so "the second one"
  // can be resolved without another fetch.
  std::string last_card;
  std::string pending_intent;
  std::int64_t pending_at = 0;
  std::int64_t updated_at = 0;
  // Unused. The column stays so databases written by older builds still open.
  std::string person_id;
  // Last three local replies that never entered the Arbiter transcript.
  std::string local_trail;
  // Mac agenda held across turns. `standing_at` is unix seconds.
  std::string standing_next;
  std::string standing_agenda;
  std::int64_t standing_at = 0;
  // Not stored. upsert keeps the previous trail unless one of these is set.
  bool push_trail = false;
  bool replace_trail = false;
  bool replace_standing = false;
};

// Append one local exchange and keep the newest three.
std::string append_local_trail(std::string_view existing, std::string_view user,
                               std::string_view spoken, std::string_view kind,
                               std::int64_t at);

// Private VOICE CONTEXT for entries newer than fifteen minutes.
// Empty when nothing in the trail is still fresh.
std::string voice_context_from_trail(std::string_view trail, std::int64_t now,
                                     std::string_view current);

// One unsent speak-back utterance. `id` is the SQLite row.
struct SpeakbackItem {
  std::int64_t id = 0;
  std::string device_id;
  std::string text;
  std::string kind;
  std::int64_t run_id = 0;
  std::int64_t created_at = 0;
  // 0 means "created_at plus the kind's lifetime" for rows written before
  // this column existed.
  std::int64_t expires_at = 0;
};

class SessionStore {
 public:
  explicit SessionStore(std::string db_path);
  ~SessionStore();

  SessionStore(const SessionStore&) = delete;
  SessionStore& operator=(const SessionStore&) = delete;

  bool open(std::string* err);

  std::optional<DeviceSession> get(const std::string& device_id) const;
  std::vector<DeviceSession> list() const;
  bool upsert(const DeviceSession& session, std::string* err);

  // Conversations this device has opened. Resume refuses any other id.
  bool remember_conversation(const std::string& device_id,
                             std::int64_t conversation_id,
                             std::string* err);
  bool owns_conversation(const std::string& device_id,
                         std::int64_t conversation_id) const;

  // Speak-back survives process restart. `mark_spoken_run` returns false when
  // this run was already recorded (including by a previous process). The queue
  // keeps utterances that could not be spoken because the device was offline
  // or busy; oldest rows past `max_queued` are dropped.
  bool has_spoken_run(std::int64_t run_id) const;
  bool mark_spoken_run(std::int64_t run_id, std::string* err);
  // expires_at == 0 stores created_at plus the lifetime for `kind`.
  std::int64_t enqueue_speakback(const std::string& device_id,
                                 const std::string& text,
                                 const std::string& kind,
                                 std::int64_t run_id,
                                 int max_queued,
                                 std::string* err,
                                 std::int64_t expires_at = 0);

  // Civil day (YYYYMMDD) a proactive utterance was spoken. 0 if never.
  bool mark_day(const std::string& key, int day, std::string* err);
  int marked_day(const std::string& key) const;

  // Integer cursor that survives restart. 0 when the key is missing.
  std::int64_t state(const std::string& key) const;
  bool set_state(const std::string& key, std::int64_t value, std::string* err);

  std::vector<SpeakbackItem> list_speakback(const std::string& device_id) const;
  std::size_t count_speakback(const std::string& device_id) const;
  bool remove_speakback(std::int64_t id, std::string* err);

  // Usefulness corpus: one row per finished turn. Oldest rows past keep_max
  // are dropped. ttfa_ms / stt_ms of -1 mean that stage did not run.
  bool record_latency(const std::string& device_id, const std::string& turn_id,
                      const std::string& path, const std::string& ttfa_kind,
                      int ttfa_ms, int stt_ms, int arbiter_ttft_ms,
                      int keep_max = 2000, std::string* err = nullptr);
  // path empty = all paths. Percentiles use -1 when that bucket has no samples
  // with a non-negative ttfa_ms.
  struct LatencyBucket {
    std::string path;
    int count = 0;
    int ttfa_p50_ms = -1;
    int ttfa_p95_ms = -1;
    int stt_p50_ms = -1;
  };
  std::vector<LatencyBucket> latency_summary(const std::string& device_id,
                                             const std::string& path = {}) const;

 private:
  std::string db_path_;
  sqlite3* db_ = nullptr;
  mutable std::mutex mu_;
};

}  // namespace intercom
