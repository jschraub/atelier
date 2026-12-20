.pragma library

// Order is significant for launcher results without a query.
const panels = Object.freeze([
    { id: "launcher", name: "Command center", width: 680, centered: true },
    { id: "ai", name: "AI Ask and Work", width: 820, centered: true,
      description: "Quick questions and OpenCode work sessions", keywords: "agents models providers chatgpt claude local opencode", icon: "brain" },
    { id: "updates", name: "Desktop updates", width: 740, centered: true,
      description: "Cached status, explicit checks and reviewed updates", keywords: "update upgrade deployment revision version packages", icon: "software-update-available" },
    { id: "health", name: "Desktop health", width: 740, centered: true,
      description: "Read-only setup, service and session diagnostics", keywords: "health diagnostics status failed services portal pipewire disk setup drift", icon: "preferences-system" },
    { id: "battery", name: "Battery and charging", width: 560,
      description: "Battery health, charge limits and power profiles", keywords: "laptop battery charging charge limit power saver balanced performance energy", icon: "battery" },
    { id: "displays", name: "Docking and displays", width: 740, centered: true,
      description: "Connected outputs, lid state and reviewed session layout", keywords: "monitor screen resolution refresh scale docking laptop external extend", icon: "video-display" },
    { id: "network", name: "Wi-Fi and network", title: "Connectivity",
      description: "Connections, Wi-Fi, VPN and connectivity", keywords: "wifi wireless internet vpn", icon: "network-wireless" },
    { id: "bluetooth", name: "Bluetooth",
      description: "Devices, pairing and Bluetooth power", keywords: "headphones mouse keyboard pair", icon: "bluetooth" },
    { id: "audio", name: "Sound",
      description: "Volume, microphone and audio controls", keywords: "audio speaker mute microphone", icon: "audio-volume-high" },
    { id: "audioDevices", name: "Audio devices",
      description: "Choose input and output devices", keywords: "headset speaker microphone sound", icon: "audio-headphones" },
    { id: "sharing", name: "Screen sharing", width: 620,
      description: "Casting and display sharing", keywords: "cast airplay miracast chromecast", icon: "video-display" },
    { id: "bindings", name: "Keyboard shortcuts", width: 940, centered: true,
      description: "Desktop and application shortcut reference", keywords: "help keys bindings", icon: "input-keyboard" },
    { id: "clipboard", name: "Clipboard", width: 680, centered: true,
      description: "Browse clipboard history", keywords: "copy paste history", icon: "edit-paste" },
    { id: "notifications", name: "Notifications",
      description: "Recent notifications and quiet mode", keywords: "alerts do not disturb", icon: "preferences-system-notifications" },
    { id: "media", name: "Media",
      description: "Playback and media controls", keywords: "music pause player", icon: "multimedia-player" },
    { id: "calendar", name: "Calendar",
      description: "Date and calendar", keywords: "today month", icon: "office-calendar" },
    { id: "power", name: "Session and power", width: 460, centered: true,
      description: "Open power options, without taking an action", keywords: "lock logout sleep suspend reboot shutdown firmware", icon: "system-shutdown" },
    { id: "tray", name: "System tray",
      description: "Background application controls", keywords: "status icons", icon: "preferences-system" }
].map(panel => Object.freeze(Object.assign({ width: 420, centered: false, title: panel.name }, panel))));

function lookup(id) {
    return panels.find(panel => panel.id === id) || null;
}
