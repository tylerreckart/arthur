#pragma once

#include <atomic>
#include <cstdint>
#include <string>
#include <vector>

namespace intercom {

// Speech-to-text provider. Transport-agnostic (HTTP PTT today, WS later).
class SttProvider {
 public:
  virtual ~SttProvider() = default;

  // Transcribe mono s16le PCM. Returns empty string on failure; error in *err.
  virtual std::string transcribe(const std::vector<std::uint8_t>& pcm,
                                 int sample_rate,
                                 int channels,
                                 std::string* err) = 0;

  // Same as transcribe. When `cancel` is set, an in-flight server call stops
  // and the result is discarded.
  virtual std::string transcribe_until(const std::vector<std::uint8_t>& pcm,
                                       int sample_rate,
                                       int channels,
                                       std::string* err,
                                       std::atomic<bool>* cancel) {
    (void)cancel;
    return transcribe(pcm, sample_rate, channels, err);
  }

  // Stop the call whose cancel flag is `cancel`, if that call is in flight.
  virtual void abandon(std::atomic<bool>* cancel) { (void)cancel; }

  virtual bool ready(std::string* detail) const = 0;
};

}  // namespace intercom
