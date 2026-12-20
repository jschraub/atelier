pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    // Built-in default tokens (neutral graphite + amber).
    readonly property var _defaults: ({
        colors: {
            background: "#181818",
            panel: "#222222",
            raised: "#303030",
            hover: "#3a3a3a",
            line: "#484848",
            text: "#e6e6e6",
            muted: "#a6a6a6",
            accent: "#e5a120",
            good: "#65c18c",
            danger: "#ef5350"
        },
        fonts: {
            ui: "Inter",
            mono: "CaskaydiaCove Nerd Font"
        },
        metrics: {
            radius: 14,
            barHeight: 40,
            barButtonPadding: 10,
            gap: 12
        }
    })

    // Root-owned Access surfaces must never load themes from an unprivileged user home.
    readonly property bool _accessMode: Qt.resolvedUrl(".").toString().startsWith("file:///etc/atelier/access/")
    readonly property string themePath: {
        if (_accessMode) return "/etc/atelier/access/theme.json";
        const explicit = Quickshell.env("ATELIER_THEME_FILE");
        if (explicit && explicit.length > 0) return explicit;
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        if (xdg && xdg.length > 0) return xdg + "/atelier/theme.json";
        const home = Quickshell.env("HOME");
        return home ? home + "/.config/atelier/theme.json" : "";
    }

    property var _overrides: ({ colors: {}, fonts: {}, metrics: {} })

    function _parseTheme(raw) {
        const empty = { colors: {}, fonts: {}, metrics: {} };
        if (!raw || typeof raw !== "string") return empty;
        try {
            const data = JSON.parse(raw);
            if (!data || typeof data !== "object" || data.version !== 1) return empty;
            const out = { colors: {}, fonts: {}, metrics: {} };
            const hex = /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/;
            if (data.colors && typeof data.colors === "object") {
                for (const key in _defaults.colors) {
                    const value = data.colors[key];
                    if (typeof value === "string" && hex.test(value)) out.colors[key] = value;
                }
            }
            if (data.fonts && typeof data.fonts === "object") {
                for (const key in _defaults.fonts) {
                    const value = data.fonts[key];
                    if (typeof value === "string" && value.trim().length > 0) out.fonts[key] = value.trim();
                }
            }
            const bounds = {
                radius: [0, 32],
                barHeight: [24, 72],
                barButtonPadding: [2, 28],
                gap: [0, 32]
            };
            if (data.metrics && typeof data.metrics === "object") {
                for (const key in bounds) {
                    const value = data.metrics[key];
                    if (typeof value === "number" && isFinite(value)
                            && Math.floor(value) === value
                            && value >= bounds[key][0] && value <= bounds[key][1]) {
                        out.metrics[key] = value;
                    }
                }
            }
            return out;
        } catch (error) {
            return empty;
        }
    }

    property FileView _themeFile: FileView {
        path: theme.themePath
        blockLoading: true
        watchChanges: true
        onLoaded: theme._overrides = theme._parseTheme(text())
        onLoadFailed: theme._overrides = { colors: {}, fonts: {}, metrics: {} }
        onFileChanged: reload()
    }

    Component.onCompleted: {
        if (themePath.length > 0) {
            const loaded = _themeFile.text();
            if (loaded && loaded.length > 0) _overrides = _parseTheme(loaded);
        }
    }

    function _color(key) { return _overrides.colors[key] !== undefined ? _overrides.colors[key] : _defaults.colors[key]; }
    function _font(key) { return _overrides.fonts[key] !== undefined ? _overrides.fonts[key] : _defaults.fonts[key]; }
    function _metric(key) { return _overrides.metrics[key] !== undefined ? _overrides.metrics[key] : _defaults.metrics[key]; }

    readonly property color background: _color("background")
    readonly property color panel: _color("panel")
    readonly property color raised: _color("raised")
    readonly property color hover: _color("hover")
    readonly property color line: _color("line")
    readonly property color text: _color("text")
    readonly property color muted: _color("muted")
    readonly property color accent: _color("accent")
    readonly property color good: _color("good")
    readonly property color danger: _color("danger")
    // Brighter red keeps small destructive labels readable on hover/raised surfaces.
    readonly property color dangerText: Qt.lighter(danger, 1.35)
    readonly property bool reducedMotion: Quickshell.env("ATELIER_REDUCED_MOTION") === "1"
    readonly property string font: _font("ui")
    readonly property string mono: _font("mono")
    readonly property int metricSize: 26
    readonly property int titleSize: 22
    readonly property int sectionSize: 16
    readonly property int bodySize: 14
    readonly property int secondarySize: 13
    readonly property int supportSize: 12
    readonly property int shortcutSize: 11
    readonly property int metadataSize: 10
    readonly property int radius: _metric("radius")
    readonly property int barHeight: _metric("barHeight")
    readonly property int barButtonPadding: _metric("barButtonPadding")
    readonly property int gap: _metric("gap")
}
