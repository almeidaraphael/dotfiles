pragma Singleton
import QtQuick
import Qt.labs.platform

QtObject {
    id: root

    property string activeTheme:         "dracula"
    property var    activeWallpapers:    ({})
    property var    sidebarMonitors:     []
    property string weatherLocation:     ""
    property string temperatureUnit:     "C"
    property string clockFormat:         "24h"
    property int    wallpaperInterval:   600
    property string wallpaperMode:       "random"
    property int    notificationTimeout: 3000
    property bool   reduceMotion:        false
    // Monitor backlight level (DDC/CI, 0-100). Shared with
    // .config/hypr/scripts/brightness.sh, which reads this file directly so
    // idle-resume and login restores don't depend on Quickshell being up.
    property int    brightness:          100
    property string ollamaBaseUrl:         "http://127.0.0.1:11434"
    property string searxUrl:              "http://127.0.0.1:8890"
    property string embeddingModel:        "nomic-embed-text"
    property int    maxFolderAttachFiles:  40
    property string preferredModel:        ""

    // Runtime-only cache-bust counter for /etc/theme-assets/avatar.png —
    // not persisted (no load()/save() entry). Every consumer of that fixed
    // path binds its Image source to this so a fresh crop shows up
    // immediately instead of only after a Quickshell restart.
    property int avatarVersion: 0

    // Two layers: config.default.json is tracked in the dotfiles repo (stowed,
    // never written at runtime); config.json is local machine state, untracked,
    // and the only file save() touches. Keys missing from config.json fall
    // back to the defaults file, then to the property initialisers above.
    readonly property string _configDir:   StandardPaths.writableLocation(
        StandardPaths.GenericConfigLocation) + "/quickshell"
    readonly property string defaultsPath: _configDir + "/config.default.json"
    readonly property string configPath:   _configDir + "/config.json"
    readonly property string homeDir:     StandardPaths.writableLocation(StandardPaths.HomeLocation)
    readonly property string picturesDir: StandardPaths.writableLocation(StandardPaths.PicturesLocation)

    // Set when config.json couldn't be read for a reason other than not
    // existing yet - e.g. Quickshell launched without
    // QML_XHR_ALLOW_FILE_READ=1. save() then refuses to run, since writing the
    // in-memory defaults back would wipe the user's real settings.
    property bool _loadFailed: false

    Component.onCompleted: load()

    // Returns the parsed object, null if the file is absent/empty, or throws
    // if it can't be read at all.
    function _readJson(path) {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", path, false)
        xhr.send()
        // A blocked read (QML_XHR_ALLOW_FILE_READ unset) doesn't throw on
        // send() and leaves responseText "" - indistinguishable from a
        // missing file unless the request state is checked: blocked stays
        // OPENED, while both a read and a missing file reach DONE.
        if (xhr.readyState !== XMLHttpRequest.DONE)
            throw new Error("local file read blocked (QML_XHR_ALLOW_FILE_READ unset?)")
        if (xhr.responseText === "") return null
        return JSON.parse(xhr.responseText)
    }

    function load() {
        try {
            var defaults = _readJson(defaultsPath)
            if (defaults) _apply(defaults)
        } catch (e) {
            console.warn("ConfigService: couldn't read " + defaultsPath + ": " + e)
        }
        try {
            var cfg = _readJson(configPath)
            if (cfg) _apply(cfg)
        } catch (e) {
            _loadFailed = true
            console.warn("ConfigService: couldn't read " + configPath + ", saving disabled: " + e)
        }
    }

    function _apply(cfg) {
        if (cfg.activeTheme !== undefined)         activeTheme         = cfg.activeTheme
        if (cfg.activeWallpapers !== undefined)    activeWallpapers    = cfg.activeWallpapers
        if (cfg.sidebarMonitors !== undefined)     sidebarMonitors     = cfg.sidebarMonitors
        if (cfg.weatherLocation !== undefined)     weatherLocation     = cfg.weatherLocation
        if (cfg.temperatureUnit !== undefined)     temperatureUnit     = cfg.temperatureUnit
        if (cfg.clockFormat !== undefined)         clockFormat         = cfg.clockFormat
        if (cfg.wallpaperInterval !== undefined)   wallpaperInterval   = cfg.wallpaperInterval
        if (cfg.wallpaperMode !== undefined)       wallpaperMode       = cfg.wallpaperMode
        if (cfg.notificationTimeout !== undefined) notificationTimeout = cfg.notificationTimeout
        if (cfg.reduceMotion !== undefined)        reduceMotion        = cfg.reduceMotion
        if (cfg.brightness !== undefined)          brightness          = cfg.brightness
        if (cfg.ollamaBaseUrl !== undefined)        ollamaBaseUrl        = cfg.ollamaBaseUrl
        if (cfg.searxUrl !== undefined)             searxUrl              = cfg.searxUrl
        if (cfg.embeddingModel !== undefined)       embeddingModel        = cfg.embeddingModel
        if (cfg.maxFolderAttachFiles !== undefined) maxFolderAttachFiles  = cfg.maxFolderAttachFiles
        if (cfg.preferredModel !== undefined)       preferredModel        = cfg.preferredModel
    }

    function save() {
        if (_loadFailed) {
            console.warn("ConfigService: not saving, config.json failed to load")
            return
        }
        var cfg = {
            activeTheme:         activeTheme,
            activeWallpapers:    activeWallpapers,
            sidebarMonitors:     sidebarMonitors,
            weatherLocation:     weatherLocation,
            temperatureUnit:     temperatureUnit,
            clockFormat:         clockFormat,
            wallpaperInterval:   wallpaperInterval,
            wallpaperMode:       wallpaperMode,
            notificationTimeout: notificationTimeout,
            reduceMotion:        reduceMotion,
            brightness:          brightness,
            ollamaBaseUrl:        ollamaBaseUrl,
            searxUrl:             searxUrl,
            embeddingModel:       embeddingModel,
            maxFolderAttachFiles: maxFolderAttachFiles,
            preferredModel:       preferredModel
        }
        var localPath = configPath.replace(/^file:\/\//, "")
        var proc = Qt.createQmlObject('import Quickshell.Io; Process {}', root)
        proc.command = ["bash", "-c", "printf '%s' \"$1\" > \"$2\"", "_",
                        JSON.stringify(cfg, null, 2), localPath]
        proc.running = true
    }
}
