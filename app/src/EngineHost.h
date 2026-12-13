#pragma once

#include <deque>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <vector>

namespace artc {
class EngineContext;
}

namespace hs {

struct ScriptedTap {
    float x = 0.0f;
    float y = 0.0f;
    long long frame = 0;
};

struct ScriptedKey {
    int key = 0;
    long long frame = 0;
};

struct ScriptedSnapshot {
    std::string path;
    long long frame = 0;
};

struct LaunchOptions {
    std::string game_path;
    std::string save_dir;
    std::string os_id = "windows";
    long long exit_at_frame = 0;
    std::vector<ScriptedTap> scripted_taps;
    std::vector<ScriptedKey> scripted_keys;
    std::vector<ScriptedSnapshot> scripted_snapshots;
};

class EngineHost {
public:
    EngineHost();
    ~EngineHost();

    EngineHost(const EngineHost &) = delete;
    EngineHost &operator=(const EngineHost &) = delete;

    void ConfigureAutomation(const LaunchOptions &opts);
    bool HasScriptedRun() const { return exit_at_frame_ > 0; }

    bool Open(const std::string &game_path, const std::string &os_id,
              const std::string &save_dir);
    void Shutdown();

    // Must be called with the OpenGL context current.
    // Returns true if a new frame was rendered into the back buffer.
    bool Tick(float backing_w, float backing_h, float points_w, float points_h);

    void ForceRedraw() { force_redraw_ = true; }

    void Pointer(float x, float y, bool move, bool down);
    void MovePointer(float x, float y);
    void Key(int key, bool down);
    void KeyPulse(int key);
    void ReleaseModifierKeys();

    void SetClockPaused(bool paused);
    void SetAudioPaused(bool paused);

    int StageWidth() const { return stage_w_; }
    int StageHeight() const { return stage_h_; }
    bool ExitRequested() const { return exit_requested_; }
    int ExitCode() const { return exit_code_; }
    bool DialogOpen() const { return dialog_open_; }
    long long FrameIndex() const { return frame_index_; }

    void FinishAutomation();

private:
    struct RawInput {
        enum class Kind { Pointer, Key, KeyPulse };
        Kind kind = Kind::Pointer;
        bool is_move = false;
        bool down = false;
        int key = 0;
        float x = 0.0f;
        float y = 0.0f;
    };

    bool Boot();
    void Enqueue(const RawInput &ev);
    void MapPoint(float px, float py, float *sx, float *sy) const;
    void DrainInput();
    void DrainQueued();
    void Step();
    void Present();

    std::unique_ptr<artc::EngineContext> ctx_;
    int stage_w_ = 1920;
    int stage_h_ = 1080;
    bool booted_ = false;
    bool dialog_open_ = false;
    bool clock_paused_ = false;
    bool audio_paused_ = false;
    bool force_redraw_ = true;
    uint64_t drawn_rev_ = ~0ull;

    float pt_w_ = 1280.0f;
    float pt_h_ = 720.0f;
    float fb_w_ = 1280.0f;
    float fb_h_ = 720.0f;

    std::mutex input_mutex_;
    std::deque<RawInput> events_;

    bool exit_requested_ = false;
    int exit_code_ = 0;

    // Optional QA automation state
    long long frame_index_ = 0;
    long long completed_frame_ = 0;
    long long exit_at_frame_ = 0;
    bool automation_reported_ = false;
    std::vector<ScriptedTap> scripted_taps_;
    std::vector<ScriptedKey> scripted_keys_;
    std::vector<ScriptedSnapshot> snapshot_queue_;
    std::vector<ScriptedSnapshot> snapshot_requests_;
    std::vector<std::string> pending_snapshots_;
    std::set<std::string> completed_snapshots_;
};

} // namespace hs
