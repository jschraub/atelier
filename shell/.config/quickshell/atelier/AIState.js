.pragma library

// The bridge owns I/O. These transitions only replace the state they change.
function initial() {
    return {
        started: false, initialized: false, live: "idle", requests: [],
        catalog: { connected: false, models: [], providers: [], projects: [], sessions: [],
                   asks: [], checkedAt: "", issue: null, defaultModel: null }
    };
}

function disconnected(state) {
    const catalog = Object.assign({}, state.catalog, {
        connected: false, stale: !!state.catalog.checkedAt
    });
    return Object.assign(initial(), { catalog });
}

function withCatalog(state, data) {
    if (!data || !["models", "providers", "projects", "sessions"].every(key => Array.isArray(data[key])))
        throw new Error("Invalid catalog");
    const connected = data.connected === true;
    const catalog = Object.assign({}, data, {
        connected,
        asks: data.asks || [],
        checkedAt: data.checkedAt || state.catalog.checkedAt,
        issue: data.issue || (connected ? null : { code: "unavailable", recovery: "start", message: data.message })
    });
    return Object.assign({}, state, { catalog });
}

function modelIndex(models, choice) {
    return choice ? models.findIndex(model =>
        model.id === choice.id && model.providerID === choice.providerID) : -1;
}

function group(action) {
    if (["init", "refresh", "start"].includes(action)) return "refresh";
    if (["create", "open", "prompt", "interrupt"].includes(action)) return "work";
    if (action.startsWith("history-") && action !== "history-cancel") return "history";
    if (["ask", "load", "cancel"].includes(action)) return action;
    return "";
}

function pending(state, name) {
    return state.requests.find(request => request.group === name);
}

function begin(state, id, action, draft) {
    const name = group(action);
    if (!state.started || (name && pending(state, name))) return null;
    if (action === "visible") return state;
    const request = { id, action, group: name, draft };
    return Object.assign({}, state, { requests: state.requests.concat([request]) });
}

function complete(state, result) {
    const request = state.requests.find(r => r.id === result.requestId && r.action === result.action);
    if (!request) return null;
    if (typeof result.ok !== "boolean") throw new Error("Invalid request result");
    const requests = state.requests.filter(r => r !== request);
    return { request, state: Object.assign({}, state, { requests }) };
}

// An empty session ID explicitly requests a new conversation.
function editAsk(draft, text, sessionId, model) {
    if (!text) return null;
    return draft ? Object.assign({}, draft, { text }) : { text, sessionId: sessionId || "", model };
}

function editWork(draft, text, selection) {
    const destination = draft.text.trim() ? draft.sessionId : selection?.id;
    return { text, sessionId: text.trim() ? destination || "" : "" };
}

function selectWork(draft, sessionId) {
    return draft.text.trim() && draft.sessionId !== sessionId ? { text: draft.text, sessionId } : draft;
}

function workDestination(draft, selection, sessions) {
    return !!draft.sessionId && draft.sessionId === selection?.id
        && sessions.some(session => session.id === draft.sessionId);
}

function completedWork(current, submitted, ok) {
    // Identical text typed again after dispatch is a different draft.
    return ok && current === submitted ? { text: "", sessionId: "" } : current;
}
