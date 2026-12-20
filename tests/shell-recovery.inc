    function findFixture(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const result = findFixture(child, name);
            if (result) return result;
        }
        return null;
    }
    function checkFixture(condition, label) {
        if (!condition) throw new Error(label);
    }
    Timer {
        interval: 100; repeat: true; running: true
        property int step: 0
        property int ticks: 0
        property int generation: 0
        readonly property var helpers: ({ battery: batteryControls, displays: displayControls,
                                         health: healthChecks, updates: updates })
        readonly property var visits: ["battery", "displays", "health", "updates", "battery"]
        onTriggered: {
            try {
                checkFixture(++ticks < 75, "timeout at " + step);
                switch (step) {
                case 0:
                    if (!root.ready) return;
                    checkFixture(Registry.panels.length === 18 && Object.keys(menu.pages).length === Registry.panels.length
                        && Registry.panels.every(p => !!menu.pages[p.id]), "missing panel implementation");
                    root.open("__proto__");
                    checkFixture(!root.panel, "unknown panel accepted");
                    root.panel = "network";
                    checkFixture(root.send("rescan") && root.networkBusy, "rescan not tracked");
                    break;
                case 1:
                    if (root.ready) return;
                    checkFixture(!root.networkBusy, "busy after exit");
                    root.panel = "power";
                    findFixture(menu.contentItem, "power-panel").choose("shutdown");
                    checkFixture(root.panel === "power" && root.message.includes("No action"), "offline power");
                    root.open("network");
                    checkFixture(!root.send("connect", {ssid: "Fixture", password: "fixture-secret"}), "offline connect");
                    checkFixture(!root.send("launch", {id: "fixture"}), "offline launch");
                    break;
                case 2: {
                    const feedback = findFixture(menu.contentItem, "menu-feedback");
                    const viewport = findFixture(menu.contentItem, "menu-viewport");
                    checkFixture(feedback.visible && feedback.y >= viewport.y + viewport.height
                        && feedback.y + feedback.height <= feedback.parent.height, "hidden feedback");
                    break;
                }
                case 3:
                    if (!root.ready || !root.networks.proton) return;
                    checkFixture(!root.networkBusy, "busy after restart");
                    root.panel = "launcher";
                    generation = root.launcherRequest;
                    root.close();
                    root.panel = "launcher";
                    break;
                case 4:
                    for (const action of root.launcherActions) {
                        for (const ok of [true, false]) {
                            root.receive(JSON.stringify({type: "result", data: { action, ok, requestId: generation, message: "stale" }}));
                            checkFixture(root.panel === "launcher" && !root.message, "stale launcher response");
                        }
                    }
                    checkFixture(root.send("launch", {id: "fixture"}), "launch rejected after recovery");
                    break;
                case 5:
                    if (root.panel) return;
                    checkFixture(Object.values(helpers).every(s => !s.started), "eager helper startup");
                    root.open(visits[0]);
                    break;
                default:
                    const service = helpers[root.panel];
                    checkFixture(service.opened && Object.values(helpers).filter(s => s.opened).length === 1,
                                 "wrong active service");
                    if (!service.started || service.busy || service.message !== "Fixture") return;
                    if (step - 5 < visits.length) {
                        root.open(visits[step - 5]);
                        break;
                    }
                    root.close();
                    checkFixture(Object.values(helpers).every(s => !s.opened), "service open after close");
                    console.log("RECOVERY_OK");
                    Qt.quit();
                }
                step++;
            } catch (error) {
                console.error("RECOVERY_FAILED", error, error.stack);
                Qt.quit();
            }
        }
    }
