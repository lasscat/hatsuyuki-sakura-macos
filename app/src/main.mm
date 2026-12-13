#import <Cocoa/Cocoa.h>
#import "AppDelegate.h"
#import "EngineHost.h"

#include <cerrno>
#include <charconv>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <limits>
#include <string>

namespace {

namespace fs = std::filesystem;

bool ParsePositiveFrame(const std::string &text, long long &frame) {
    const auto res = std::from_chars(text.data(), text.data() + text.size(), frame);
    return res.ec == std::errc() && res.ptr == text.data() + text.size() && frame > 0;
}

bool ParseInt(const std::string &text, int &value) {
    const auto res = std::from_chars(text.data(), text.data() + text.size(), value);
    return res.ec == std::errc() && res.ptr == text.data() + text.size() && value > 0;
}

bool ParseCoord(const std::string &text, float &value) {
    char *end = nullptr;
    errno = 0;
    value = std::strtof(text.c_str(), &end);
    return !text.empty() && text.find_first_of(" \t\r\n\f\v") == std::string::npos &&
           end == text.c_str() + text.size() && errno != ERANGE &&
           std::isfinite(value) &&
           static_cast<double>(value) >= std::numeric_limits<int>::min() &&
           static_cast<double>(value) <= std::numeric_limits<int>::max();
}

int ParseArgs(int argc, char **argv, hs::LaunchOptions &opts) {
    auto bad = [](const std::string &msg) {
        std::fprintf(stderr, "HatsuyukiSakura: %s\n", msg.c_str());
        return 2;
    };

    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        // Ignore macOS LaunchServices process serial number flag.
        if (arg.rfind("-psn_", 0) == 0) continue;
        // Ignore macOS ApplePersistence/NSUserDefaults flags (-AppleLanguages, etc.)
        if (arg.size() > 1 && arg[0] == '-' && arg[1] != '-') {
            if (i + 1 < argc && argv[i + 1][0] != '-') ++i;
            continue;
        }
        if (arg == "--help" || arg == "-h") {
            std::fprintf(stderr,
                         "Usage: HatsuyukiSakura [game-dir|pack.pfs]\n"
                         "  [--game-dir <path>] [--save-dir <path>] [--os windows|android]\n"
                         "  [--frames N | --exit-at-frame N]\n"
                         "  [--tap x,y@frame]... [--key code@frame]... [--snapshot out.png@frame]...\n");
            return -1;
        }
        if (arg.rfind("--", 0) != 0) {
            if (!opts.game_path.empty()) return bad("multiple game paths specified");
            opts.game_path = arg;
            continue;
        }
        if (i + 1 >= argc || !*argv[i + 1]) {
            return bad("missing value for " + arg);
        }
        const std::string val = argv[++i];
        if (arg == "--game-dir") {
            opts.game_path = val;
        } else if (arg == "--save-dir") {
            opts.save_dir = val;
        } else if (arg == "--os") {
            if (val != "windows" && val != "android") return bad("invalid --os: " + val);
            opts.os_id = val;
        } else if (arg == "--frames" || arg == "--exit-at-frame") {
            if (opts.exit_at_frame > 0 || !ParsePositiveFrame(val, opts.exit_at_frame))
                return bad("invalid frame limit: " + val);
        } else if (arg == "--tap") {
            float x = 0.0f, y = 0.0f;
            long long frame = 0;
            const auto comma = val.find(',');
            const auto at = val.rfind('@');
            if (comma == std::string::npos || at == std::string::npos || comma >= at ||
                !ParseCoord(val.substr(0, comma), x) ||
                !ParseCoord(val.substr(comma + 1, at - comma - 1), y) ||
                !ParsePositiveFrame(val.substr(at + 1), frame)) {
                return bad("invalid --tap: " + val);
            }
            opts.scripted_taps.push_back({x, y, frame});
        } else if (arg == "--key") {
            int key = 0;
            long long frame = 0;
            const auto at = val.rfind('@');
            if (at == std::string::npos || at == 0 ||
                !ParseInt(val.substr(0, at), key) ||
                !ParsePositiveFrame(val.substr(at + 1), frame)) {
                return bad("invalid --key: " + val);
            }
            opts.scripted_keys.push_back({key, frame});
        } else if (arg == "--snapshot") {
            long long frame = 0;
            const auto at = val.rfind('@');
            if (at == std::string::npos || at == 0 ||
                !ParsePositiveFrame(val.substr(at + 1), frame)) {
                return bad("invalid --snapshot: " + val);
            }
            const std::string path = val.substr(0, at);
            std::error_code ec;
            const auto absPath = fs::absolute(path, ec).lexically_normal();
            if (ec) return bad("invalid snapshot path: " + path);
            const auto status = fs::symlink_status(absPath, ec);
            if (fs::exists(status) || (ec && ec != std::errc::no_such_file_or_directory)) {
                return bad("snapshot path exists or is inaccessible: " + path);
            }
            opts.scripted_snapshots.push_back({absPath.string(), frame});
        } else {
            return bad("unknown option: " + arg);
        }
    }
    return 0;
}

} // namespace

int main(int argc, char **argv) {
    @autoreleasepool {
        hs::LaunchOptions options;
        const int rc = ParseArgs(argc, argv, options);
        if (rc != 0) return rc < 0 ? 0 : rc;

        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];

        HSAppDelegate *delegate = [[HSAppDelegate alloc] initWithOptions:options];
        [app setDelegate:delegate];
        [app run];
        return delegate.exitCode;
    }
}
