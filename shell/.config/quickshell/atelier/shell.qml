import QtQuick
import Quickshell
import Quickshell.Io
import "PanelRegistry.js" as Registry

ShellRoot {
    id: root
    readonly property bool preview: Quickshell.env("ATELIER_PREVIEW") === "1"
    readonly property bool testing: Quickshell.env("ATELIER_TEST") === "1"
    property var state: ({})
    property var apps: []
    property var searchProvider: ({ available: false, name: "", reason: "" })
    property var calculation: ({ value: "", error: "" })
    property int launcherRequest: 0
    property var controlContext: ({ connections: [], proton: false })
    property var commandController: controlActions
    property var fileService: files
    property var aiService: ai
    property var updateService: updates
    property var batteryService: batteryControls
    property var displayService: displayControls
    property var pinService: commandPins
    property var healthService: healthChecks
    property var bindings: []
    property var bindingContext: ({ tabs: [], tools: [], selected: "desktop" })
    property int bindingRequest: 0
    property string bindingWindowAddress: ""
    property var lastApplication: ({})
    property var networks: ({ items: [], vpns: [], proton: false })
    property string panel: ""
    onPanelChanged: launcherRequest++
    property string message: ""
    property bool panelNetworkBusy: false
    readonly property bool networkBusy: panelNetworkBusy || controlActions.networkBusy
    property var bootOptions: ({})
    property string powerPending: ""
    property var desktopServices: services.item
    // Clipboard payloads stay in its private service, never shell status/IPC.
    property var clipboardService: clipboard.item
    property var sharingService: sharing.item
    property var chosenScreen: null
    property var menuScreen: chosenScreen && Quickshell.screens.indexOf(chosenScreen) >= 0
                             ? chosenScreen : focusedScreen()
    property var notificationService: notifications.item
    property bool ready: false
    readonly property var launcherActions: ["launch", "launch-action", "web-search", "copy-calculation"]
    readonly property var networkActions: ["connect", "rescan", "wifi", "vpn"]

    function focusedScreen() {
        const monitors = state.monitors || [];
        const monitor = monitors.find(m => m.focused);
        return Quickshell.screens.find(s => monitor && s.name === monitor.name) || Quickshell.screens[0] || null;
    }
    function send(action, extra) {
        if (!ready || !backend.running) {
            message = "System connection unavailable. No action was queued.";
            return false;
        }
        const owner = launcherActions.includes(action) ? { requestId: launcherRequest } : {};
        backend.write(JSON.stringify(Object.assign({}, extra, owner, { action })) + "\n");
        if (networkActions.includes(action)) { panelNetworkBusy = true; message = ""; }
        return true;
    }
    // Reconstruct reads from the visible panel. Never retain requests across restarts.
    function refreshPanel() {
        if (panel === "launcher") send("apps");
        if (panel === "bindings") refreshBindings();
        if (panel === "network") send("networks");
    }
    function open(name, output) {
        if (!Registry.lookup(name)) return;
        chosenScreen = output || focusedScreen();
        panel = panel === name ? "" : name;
        message = "";
        if (panel === "launcher") commandPins.prepare();
        if (panel === "bindings") bindingWindowAddress = lastApplication.address || "";
        if (ready) refreshPanel();
        if (panel === "ai") ai.prepare(ai.mode, "", "", false, null);
    }
    function showAI(mode, draft, query, submit, model) {
        chosenScreen = menuScreen;
        panel = "ai"; message = "";
        ai.prepare(mode || "ask", draft || "", query || "", !!submit, model);
    }
    function refreshBindings() {
        bindingContext = { tabs: [], tools: [], selected: "desktop" };
        bindingRequest++;
        send("bindings", { windowAddress: bindingWindowAddress, requestId: bindingRequest });
    }
    function advancedPower(choice) {
        if (powerPending || !["firmware", "boot-menu"].includes(choice)) return;
        if (!ready || !backend.running) {
            message = "Reboot connection unavailable. Reopen Advanced options after the connection recovers.";
            return;
        }
        powerPending = choice;
        message = "";
        send("power", { choice: choice });
    }
    function close() { panel = ""; message = ""; }
    function receive(line) {
        try {
            const event = JSON.parse(line);
            switch (event.type) {
            case "state":
                state = event.data;
                if (!ready) {
                    ready = true;
                    refreshPanel();
                }
                if (state.window && state.window.address && state.window.class
                        && !["qs", "quickshell"].includes(state.window.class.toLowerCase()))
                    lastApplication = { address: state.window.address };
                break;
            case "apps": apps = event.data; break;
            case "search-provider": searchProvider = event.data; break;
            case "control-context": controlContext = event.data; break;
            case "calculation":
                if (panel === "launcher" && event.data.requestId === launcherRequest) calculation = event.data;
                break;
            case "bindings": bindings = event.data; break;
            case "binding-context":
                if (event.data.requestId === bindingRequest) bindingContext = event.data;
                break;
            case "networks": networks = event.data; break;
            case "boot-options": bootOptions = event.data; break;
            case "notice": message = event.data; break;
            case "osd": if (root.panel !== "audio") osd.show(event.data.kind, event.data.percent, event.data.muted); break;
            case "result":
                if (launcherActions.includes(event.data.action)
                        && (panel !== "launcher" || event.data.requestId !== launcherRequest)) break;
                if (event.data.action === "command-control") {
                    controlActions.backendResult(event.data);
                    break;
                }
                if (event.data.action === "power" && event.data.choice === powerPending) {
                    powerPending = "";
                    if (event.data.ok && panel === "power") close();
                }
                if (networkActions.includes(event.data.action)) {
                    panelNetworkBusy = false;
                    if (panel !== "network") break;
                }
                if (!event.data.ok) message = event.data.message;
                else {
                    if (networkActions.includes(event.data.action)) message = "";
                    if (event.data.action === "wifi") send("networks");
                    if (launcherActions.includes(event.data.action)) close();
                }
                break;
            }
        } catch (error) { console.warn("Atelier received invalid backend data"); }
    }
    IpcHandler {
        target: "shell"
        function refreshKeepAwake(): void {
            if (root.ready) root.send("refresh-awake");
        }
        function toggle(name: string): void {
            root.open(name);
        }
        function showOsd(kind: string, percent: int, muted: bool): void { osd.show(kind, percent, muted); }
        function wallpaperReady(): bool {
            return backgrounds.instances.length > 0 && Array.from(backgrounds.instances).every(w => w.ready);
        }
        function features(): string {
            return JSON.stringify({ services: !!root.desktopServices, outputs: root.desktopServices ? root.desktopServices.outputs.length : 0,
                inputs: root.desktopServices ? root.desktopServices.inputs.length : 0, players: root.desktopServices ? root.desktopServices.players.length : 0,
                trayItems: root.desktopServices ? root.desktopServices.trayItems.length : 0,
                clipboard: !!root.clipboardService && root.clipboardService.ready,
                sharing: !!root.sharingService && root.sharingService.started,
                wallpaper: backgrounds.instances.length > 0 && Array.from(backgrounds.instances).every(w => w.ready) });
        }
        function close(): void { root.close(); }
        function health(): string { return root.ready ? "ready" : "starting"; }
        function status(): string {
            const rect = menu.cardGeometry;
            return JSON.stringify({ panel: root.panel, ready: root.ready, preview: root.preview,
                shortcutTabs: root.bindingContext.tabs.map(t => t.label), shortcutTarget: root.bindingContext.selected,
                monitor: root.menuScreen ? root.menuScreen.name : "", geometry: { x: rect.x, y: rect.y, width: rect.width, height: rect.height } });
        }
    }
    Process {
        id: backend
        command: ["python3", "-B", Qt.resolvedUrl("backend.py").toString().replace("file://", "")]
        stdinEnabled: true
        running: true
        stdout: SplitParser { onRead: line => root.receive(line) }
        stderr: SplitParser { onRead: console.warn("Atelier backend reported an error") }
        onExited: {
            const pendingControl = controlActions.busy || root.networkBusy;
            controlActions.reset();
            root.panelNetworkBusy = false;
            root.ready = false;
            root.bootOptions = {};
            root.message = root.powerPending
                ? "Reboot connection interrupted; the result is unknown. Reopen Advanced options to check support. No reboot request will be retried."
                : pendingControl ? "System connection interrupted; the action result is unknown. No action will be retried."
                : "System connection interrupted. Reopen the panel if needed.";
            root.powerPending = "";
            restartBackend.restart();
        }
    }
    Timer { id: restartBackend; interval: 2000; onTriggered: backend.running = true }
    CommandControls { id: controlActions; shell: root }
    BatteryService { id: batteryControls; opened: root.panel === "battery" }
    DisplayService { id: displayControls; opened: root.panel === "displays" }
    PinService { id: commandPins }
    HealthService { id: healthChecks; opened: root.panel === "health" }
    FileService { id: files; onOpened: if (root.panel === "launcher") root.close() }
    AIService { id: ai; shell: root }
    UpdateService { id: updates; opened: root.panel === "updates" }
    Variants {
        model: root.testing ? [] : Quickshell.screens
        Bar {
            required property var modelData
            screen: modelData
            shell: root
        }
    }
    MenuWindow { id: menu; shell: root }
    Osd { id: osd; shell: root }
    Loader { id: services; active: !root.testing && !root.preview; sourceComponent: Component { DesktopServices {} } }
    Loader {
        id: sharing
        // Idle helper only: discovery/capture begins with an explicit panel action.
        active: !root.testing && !root.preview
        sourceComponent: Component { SharingService {} }
    }
    Loader {
        id: clipboard
        active: !root.testing && !root.preview
        sourceComponent: Component {
            ClipboardService {
                opened: root.panel === "clipboard"
                onCopied: if (root.panel === "clipboard") root.close()
            }
        }
    }
    Variants {
        id: backgrounds
        model: root.preview || root.testing || !root.state.wallpaper ? [] : Quickshell.screens
        Wallpaper { required property var modelData; screen: modelData; path: root.state.wallpaper || "" }
    }
    Loader {
        id: notifications
        active: !root.preview && !root.testing
        sourceComponent: Component { NotificationService { shell: root } }
    }
}
