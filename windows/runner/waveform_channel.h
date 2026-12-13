#ifndef RUNNER_WAVEFORM_CHANNEL_H_
#define RUNNER_WAVEFORM_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

// The worker posts a notification, never a pointer or Flutter response.
// Deliver and destruction both run on the engine's platform thread.
class WaveformChannel {
 public:
  static constexpr UINT kReady = WM_APP + 0x416;

  WaveformChannel(HWND window, flutter::BinaryMessenger* messenger);
  ~WaveformChannel();
  void Deliver();

 private:
  struct State;
  std::unique_ptr<State> state_;
};

#endif  // RUNNER_WAVEFORM_CHANNEL_H_
