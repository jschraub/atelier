function overflow(panel) {
    const problems = [];
    function visit(item) {
        if (!item.visible) return;
        if (["panel-title", "ai-connection-status"].includes(item.objectName) && item.truncated)
            problems.push([item.objectName, "truncated", item.width, item.implicitWidth]);
        const button = item.hintShortcut !== undefined && item.showShortcut !== undefined;
        const wraps = item.wrapMode !== undefined && item.wrapMode !== Text.NoWrap && item.elide === Text.ElideNone;
        if (button || wraps || item.popup !== undefined || item.objectName === "ai-connection-status") {
            const x = item.mapToItem(panel, 0, 0).x;
            const right = x + (wraps ? Math.max(item.contentWidth, item.width) : item.width);
            const standardLabel = button && item.contentItem.shortcutWidth !== undefined;
            if (x < -1 || right > panel.width + 1 || item.width <= 0 ||
                    (standardLabel && item.width + 1 < item.implicitWidth) ||
                    (wraps && (item.contentHeight > item.height + 1 || item.contentWidth > item.width + 1)))
                problems.push([item.objectName || String(item), x, right, item.width, item.implicitWidth, item.height]);
        }
        for (const child of item.children || []) visit(child);
    }
    visit(panel);
    return problems;
}
