#include "waveform_channel.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <wrl/client.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <deque>
#include <filesystem>
#include <map>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace {
using Value = flutter::EncodableValue;
using Reply = std::unique_ptr<flutter::MethodResult<Value>>;
using Microsoft::WRL::ComPtr;
constexpr DWORD kAudio = static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);

struct Job {
  int64_t id;
  std::wstring path;
  std::atomic_bool cancelled{false};
  HRESULT status = E_PENDING;
  std::vector<double> energy;
};

// Media Foundation returns interleaved, little-endian samples. Integer PCM
// uses unsigned values only for 8-bit audio. Read unaligned frames safely.
struct Format {
  UINT32 rate = 0;
  UINT32 channels = 0;
  UINT32 bytes = 0;
  bool floating = false;

  double Read(const BYTE* data) const {
    if (floating) {
      float value;
      std::memcpy(&value, data, sizeof(value));
      return std::isfinite(value) ? std::clamp(value, -1.f, 1.f) : 0.;
    }
    if (bytes == 1) return (data[0] - 128) / 128.;
    // Align the sign bit with bit 31, including packed 24-bit samples.
    int32_t value = 0;
    std::memcpy(reinterpret_cast<BYTE*>(&value) + (4 - bytes), data, bytes);
    return value / 2147483648.;
  }
};

#define CHECK_MF(expr)                       \
  do {                                       \
    const HRESULT status = (expr);           \
    if (FAILED(status)) return status;       \
  } while (false)

HRESULT ReadFormat(IMFSourceReader* reader, Format& format) {
  ComPtr<IMFMediaType> type;
  CHECK_MF(reader->GetCurrentMediaType(kAudio, &type));
  GUID subtype;
  UINT32 bits;
  CHECK_MF(type->GetGUID(MF_MT_SUBTYPE, &subtype));
  CHECK_MF(type->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, &format.rate));
  CHECK_MF(type->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, &format.channels));
  CHECK_MF(type->GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, &bits));
  format.floating = subtype == MFAudioFormat_Float;
  if ((!format.floating && subtype != MFAudioFormat_PCM) ||
      (format.floating && bits != 32) || bits == 0 || bits > 32 || bits % 8 ||
      format.rate < 100 || format.channels == 0 || format.channels > 256) {
    return MF_E_INVALIDMEDIATYPE;
  }
  format.bytes = bits / 8;
  return S_OK;
}

class EnergyWindows {
 public:
  explicit EnergyWindows(std::vector<double>& energy) : energy_(energy) {}

  HRESULT Append(const Format& format, const BYTE* data, DWORD length) {
    const UINT32 stride = format.bytes * format.channels;
    if (length % stride != 0) return MF_E_INVALID_STREAM_DATA;
    for (DWORD left = length; left > 0; left -= stride) {
      for (UINT32 c = 0; c < format.channels; ++c, data += format.bytes) {
        const double sample = format.Read(data);
        sum_ += sample * sample;
      }
      count_ += format.channels;
      // Carry the fractional frame over for rates such as 22,050 Hz.
      phase_ += 100;
      if (phase_ >= format.rate) {
        phase_ -= format.rate;
        Flush();
      }
    }
    return S_OK;
  }

  void Flush() {
    if (count_) energy_.push_back(sum_ / static_cast<double>(count_));
    count_ = 0;
    sum_ = 0;
  }

 private:
  std::vector<double>& energy_;
  double sum_ = 0;
  uint64_t count_ = 0;
  uint64_t phase_ = 0;
};

HRESULT Decode(Job& job) {
  ComPtr<IMFSourceReader> reader;
  CHECK_MF(MFCreateSourceReaderFromURL(job.path.c_str(), nullptr, &reader));
  CHECK_MF(reader->SetStreamSelection(
      static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS), FALSE));
  CHECK_MF(reader->SetStreamSelection(kAudio, TRUE));
  ComPtr<IMFMediaType> request;
  CHECK_MF(MFCreateMediaType(&request));
  CHECK_MF(request->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio));
  CHECK_MF(request->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float));
  if (FAILED(reader->SetCurrentMediaType(kAudio, nullptr, request.Get()))) {
    CHECK_MF(request->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM));
    CHECK_MF(reader->SetCurrentMediaType(kAudio, nullptr, request.Get()));
  }
  Format format;
  CHECK_MF(ReadFormat(reader.Get(), format));
  EnergyWindows windows(job.energy);
  while (!job.cancelled.load()) {
    ComPtr<IMFSample> sample;
    DWORD flags = 0;
    CHECK_MF(reader->ReadSample(kAudio, 0, nullptr, &flags, nullptr, &sample));
    if (flags & MF_SOURCE_READERF_ERROR) return MF_E_INVALID_STREAM_DATA;
    if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) {
      const UINT32 rate = format.rate;
      CHECK_MF(ReadFormat(reader.Get(), format));
      if (format.rate != rate) return MF_E_INVALIDMEDIATYPE;
    }
    if (sample) {
      ComPtr<IMFMediaBuffer> buffer;
      CHECK_MF(sample->ConvertToContiguousBuffer(&buffer));
      BYTE* data = nullptr;
      DWORD length = 0;
      CHECK_MF(buffer->Lock(&data, nullptr, &length));
      const HRESULT appended = windows.Append(format, data, length);
      CHECK_MF(buffer->Unlock());
      if (FAILED(appended)) return appended;
    }
    if (flags & MF_SOURCE_READERF_ENDOFSTREAM) {
      windows.Flush();
      return job.energy.empty() ? MF_E_INVALID_STREAM_DATA : S_OK;
    }
  }
  return E_ABORT;
}
#undef CHECK_MF

const Value* Argument(const flutter::EncodableMap* args, const char* key) {
  if (!args) return nullptr;
  const auto found = args->find(Value(key));
  return found == args->end() ? nullptr : &found->second;
}

std::wstring NativePath(const Value* value) {
  const auto* utf8 = value ? std::get_if<std::string>(value) : nullptr;
  if (!utf8 || utf8->empty() || utf8->size() > 131072 ||
      utf8->find('\0') != std::string::npos) {
    return {};
  }
  const int size = static_cast<int>(utf8->size());
  const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                        utf8->data(), size, nullptr, 0);
  if (length <= 0) return {};
  std::wstring path(length, L'\0');
  if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8->data(), size,
                           path.data(), length) ||
      !std::filesystem::path(path).is_absolute()) {
    return {};
  }
  return path;
}
}  // namespace

struct WaveformChannel::State {
  explicit State(HWND target, flutter::BinaryMessenger* messenger)
      : window(target),
        channel(messenger, "dev.swar.hello_res/waveform",
                &flutter::StandardMethodCodec::GetInstance()) {
    channel.SetMethodCallHandler(
        [this](const flutter::MethodCall<Value>& call, Reply reply) {
          Handle(call, std::move(reply));
        });
  }

  ~State() {
    channel.SetMethodCallHandler(nullptr);
    for (auto& entry : pending) entry.second.job->cancelled = true;
    {
      std::lock_guard<std::mutex> lock(mutex);
      stopping = true;
    }
    wake.notify_one();
    if (worker.joinable()) worker.join();
    for (auto& entry : pending) {
      entry.second.reply->Error("cancelled", "Window closed.");
    }
  }

  void Handle(const flutter::MethodCall<Value>& call, Reply reply) {
    const auto& method = call.method_name();
    if (method != "analyze" && method != "cancel") {
      reply->NotImplemented();
      return;
    }
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    const auto* request = Argument(args, "request");
    if (!request || (!std::holds_alternative<int32_t>(*request) &&
                     !std::holds_alternative<int64_t>(*request))) {
      reply->Error("arguments", "Expected an integer request ID.");
      return;
    }
    const int64_t id = request->LongValue();
    const auto found = pending.find(id);
    if (method == "cancel") {
      if (found != pending.end()) {
        found->second.job->cancelled = true;
        auto cancelled = std::move(found->second.reply);
        pending.erase(found);
        cancelled->Error("cancelled", "Analysis cancelled.");
      }
      reply->Success();
      return;
    }
    auto job = std::make_shared<Job>();
    job->id = id;
    job->path = NativePath(Argument(args, "path"));
    if (job->path.empty() || found != pending.end()) {
      reply->Error("arguments", "Expected an absolute path and new request ID.");
      return;
    }
    pending.emplace(id, Pending{job, std::move(reply)});
    if (!worker.joinable()) worker = std::thread(&State::Run, this);
    {
      std::lock_guard<std::mutex> lock(mutex);
      queued.push_back(std::move(job));
    }
    wake.notify_one();
  }

  void Run() {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
    const HRESULT com = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    const HRESULT mf = SUCCEEDED(com) ? MFStartup(MF_VERSION) : com;
    for (;;) {
      std::shared_ptr<Job> job;
      {
        std::unique_lock<std::mutex> lock(mutex);
        wake.wait(lock, [this] { return stopping || !queued.empty(); });
        if (stopping) break;
        job = std::move(queued.front());
        queued.pop_front();
      }
      if (job->cancelled) continue;
      job->status = SUCCEEDED(mf) ? Decode(*job) : mf;
      if (job->cancelled) continue;
      {
        std::lock_guard<std::mutex> lock(mutex);
        ready.push_back(std::move(job));
      }
      // A saturated message queue should not strand the final response.
      while (!PostMessageW(window, WaveformChannel::kReady, 0, 0)) {
        if (GetLastError() != ERROR_NOT_ENOUGH_QUOTA) break;
        std::unique_lock<std::mutex> lock(mutex);
        if (stopping || ready.empty()) break;
        wake.wait_for(lock, std::chrono::milliseconds(10));
      }
    }
    if (SUCCEEDED(mf)) MFShutdown();
    if (SUCCEEDED(com)) CoUninitialize();
  }

  void Deliver() {
    std::deque<std::shared_ptr<Job>> finished;
    {
      std::lock_guard<std::mutex> lock(mutex);
      finished.swap(ready);
    }
    for (auto& job : finished) {
      const auto found = pending.find(job->id);
      // Cancellation can race a posted notification and IDs can be reused.
      if (found == pending.end() || found->second.job != job) continue;
      auto reply = std::move(found->second.reply);
      pending.erase(found);
      if (FAILED(job->status)) {
        reply->Error("decode", "Media Foundation could not decode this file.",
                     Value(static_cast<int32_t>(job->status)));
      } else {
        reply->Success(Value(std::move(job->energy)));
      }
    }
  }

  // Only the UI thread owns Flutter callbacks. The worker receives plain
  // paths and publishes data through the mutex-protected completion queue.
  struct Pending {
    std::shared_ptr<Job> job;
    Reply reply;
  };
  const HWND window;
  flutter::MethodChannel<Value> channel;
  std::map<int64_t, Pending> pending;
  std::mutex mutex;
  std::condition_variable wake;
  bool stopping = false;
  std::deque<std::shared_ptr<Job>> queued;
  std::deque<std::shared_ptr<Job>> ready;
  std::thread worker;
};

WaveformChannel::WaveformChannel(HWND window, flutter::BinaryMessenger* messenger)
    : state_(std::make_unique<State>(window, messenger)) {}

WaveformChannel::~WaveformChannel() = default;

void WaveformChannel::Deliver() {
  state_->Deliver();
}
