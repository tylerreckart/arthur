#include "intercom/session_store.hpp"

#include <filesystem>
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
  const auto dir =
      std::filesystem::temp_directory_path() / "arthur-latency-store-test";
  std::filesystem::remove_all(dir);
  std::filesystem::create_directories(dir);
  const auto db = (dir / "sessions.db").string();

  intercom::SessionStore store(db);
  std::string err;
  CHECK(store.open(&err));

  CHECK(store.record_latency("hall", "t1", "fast", "fast", 120, 40, -1, 10, &err));
  CHECK(store.record_latency("hall", "t2", "fast", "fast", 200, 50, -1, 10, &err));
  CHECK(store.record_latency("hall", "t3", "fast", "ack", 800, 45, -1, 10, &err));
  CHECK(store.record_latency("hall", "t4", "arbiter", "answer", 2200, 60, 900, 10,
                             &err));
  CHECK(store.record_latency("desk", "t5", "fast", "fast", 90, 30, -1, 10, &err));

  // keep_max trims oldest for that device.
  for (int i = 0; i < 12; ++i) {
    CHECK(store.record_latency("hall", "trim-" + std::to_string(i), "fast", "fast",
                                100 + i, 10, -1, 5, &err));
  }
  auto hall_fast = store.latency_summary("hall", "fast");
  CHECK(hall_fast.size() == 1);
  if (!hall_fast.empty()) {
    CHECK(hall_fast[0].count == 5);
    CHECK(hall_fast[0].ttfa_p50_ms >= 100);
    CHECK(hall_fast[0].ttfa_p95_ms >= hall_fast[0].ttfa_p50_ms);
  }

  auto desk = store.latency_summary("desk");
  CHECK(desk.size() == 1);
  if (!desk.empty()) {
    CHECK(desk[0].path == "fast");
    CHECK(desk[0].count == 1);
    CHECK(desk[0].ttfa_p50_ms == 90);
    CHECK(desk[0].ttfa_p95_ms == 90);
  }

  auto empty = store.latency_summary("missing");
  CHECK(empty.empty());

  std::filesystem::remove_all(dir);
  if (g_fails) {
    std::cerr << g_fails << " failed\n";
    return 1;
  }
  std::cout << "ok\n";
  return 0;
}
