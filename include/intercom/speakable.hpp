#pragma once

#include <string>
#include <string_view>
#include <vector>

namespace intercom {

// Drops tool writs (/mem, /fetch, /search, and the same lines without the
// slash) so a voice surface never reads a memory search or a URL fetch.
// An incomplete writ stays buffered until the line resolves.
class ToolSpeechGate {
 public:
  std::string push(std::string_view delta);
  std::string flush();

 private:
  std::string drain(bool flush);

  std::string held_;
};

// Rewrite assistant text so TTS speaks it the way a person would say it:
// no markdown, no LaTeX, spoken ordinals, compound hyphens (not "minus").
std::string to_speakable(std::string_view text);

// Open depth>0 streams on one Arbiter turn. `/parallel` children and
// reconcile JIT clones both show up here; the master (depth 0) does not.
// `agents()` is start order, one entry per open stream, so the same id
// can appear twice when two children share a specialist.
class DelegationRoster {
 public:
  void start(int stream_id, int depth, std::string_view agent = {});
  void end(int stream_id, int depth);
  int open() const { return static_cast<int>(slots_.size()); }
  std::vector<std::string> agents() const;
  std::string agent_for(int stream_id) const;

 private:
  struct Slot {
    int stream_id = -1;
    std::string agent;
  };
  std::vector<Slot> slots_;
};

// JSON object for a `working` socket event. `tool` stays the phase or the
// tool name. `agents` lists who is still open.
std::string working_event_value(std::string_view tool,
                                const std::vector<std::string>& agents);

}  // namespace intercom
