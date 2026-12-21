"""Launcher control policy, bounded arithmetic and browser-owned search."""
import ast
import math
from pathlib import Path
import subprocess
import sys


POWER_OPERATIONS = {"reboot": "reboot", "shutdown": "poweroff", "suspend": "suspend"}
VOLUME_SET = ("volume-set", "mic-volume-set")
VOLUME_STEP = ("volume-up", "volume-down")
MUTE = ("mute", "unmute", "mute-toggle", "mic-mute", "mic-unmute", "mic-mute-toggle")
AUDIO_CONTROLS = VOLUME_SET + VOLUME_STEP + MUTE
WIFI_TYPES = ("802-11-wireless", "wifi")
VPN_TYPES = ("vpn", "wireguard")


def connection_context(profiles, active, proton):
    active_ids = {profile["uuid"] for profile in active}
    allowed = WIFI_TYPES if proton else WIFI_TYPES + VPN_TYPES
    return {"proton": proton, "connections": [
        {**profile, "active": profile["uuid"] in active_ids}
        for profile in profiles if profile["type"] in allowed
    ]}


def run_control(request, *, command, connections, dispatch):
    """Resolve stateful controls at activation. Power requires a synchronous result."""
    identifier = request.get("id")
    if identifier == "wifi-toggle":
        state = command(["nmcli", "radio", "wifi"])
        if state not in ("enabled", "disabled"):
            raise ValueError("Wi-Fi state is unavailable. Open Connectivity for details.")
        return dispatch({"action": "wifi", "enabled": state == "disabled"})
    if isinstance(identifier, str) and identifier in POWER_OPERATIONS:
        try:
            command(["systemctl", POWER_OPERATIONS[identifier]], timeout=30, stdin=subprocess.DEVNULL)
        except (OSError, subprocess.SubprocessError):
            raise ValueError("Power request failed, was cancelled, or its result is unknown. "
                             "No fallback or retry was attempted.") from None
        return
    if identifier in ("connection-up", "connection-down"):
        uuid = request.get("uuid")
        if not isinstance(uuid, str) or not any(
                c["uuid"] == uuid and c["type"] in WIFI_TYPES + VPN_TYPES for c in connections()):
            raise ValueError("Saved connection is no longer available. Open Connectivity.")
        command(["nmcli", "--wait", "20", "connection",
                 "up" if identifier == "connection-up" else "down", "uuid", uuid],
                timeout=25, stdin=subprocess.DEVNULL)
        return
    return dispatch(control_request(identifier, request.get("value")))


def control_request(identifier, value=None):
    """Translate a fixed control vocabulary, never command text, to panel actions."""
    if not isinstance(identifier, str):
        raise ValueError("Choose an available control.")
    if identifier in VOLUME_SET:
        if type(value) is not int or not 0 <= value <= 100:
            raise ValueError("Volume must be a whole percentage from 0 to 100.")
        return {"action": "volume" if identifier == "volume-set" else "mic-volume", "percent": value}
    if identifier in VOLUME_STEP:
        return {"action": "volume-step", "delta": 5 if identifier == "volume-up" else -5}
    if identifier in ("lock", "logout", "reboot", "shutdown", "suspend"):
        return {"action": "power", "choice": identifier}
    if identifier in MUTE:
        return {"action": "mic-mute" if identifier.startswith("mic-") else "mute",
                "mode": "toggle" if identifier.endswith("toggle") else "off" if "unmute" in identifier else "on"}
    if identifier in ("wifi-on", "wifi-off"):
        return {"action": "wifi", "enabled": identifier == "wifi-on"}
    if identifier == "awake":
        return {"action": "awake"}
    if identifier == "vpn-manager":
        return {"action": "vpn"}
    raise ValueError("Control is no longer available.")


def calculate(expression):
    if not isinstance(expression, str) or not expression.strip():
        raise ValueError("Enter an expression, for example (24 + 6) / 3.")
    if len(expression) > 256:
        raise ValueError("Expression is too long (maximum 256 characters).")
    try:
        tree = ast.parse(expression.strip().replace("^", "**"), mode="eval")
        if sum(1 for _ in ast.walk(tree)) > 96:
            raise ValueError("Expression is too complex.")

        def bounded(value):
            if type(value) not in (int, float) or not math.isfinite(value) or abs(value) > 1e100:
                raise ValueError("Result is outside the supported range.")
            return value

        def visit(node, depth=0):
            if depth > 16:
                raise ValueError("Expression is too deeply nested.")
            child = lambda n: visit(n, depth + 1)
            if isinstance(node, ast.Constant) and type(node.value) in (int, float):
                return bounded(node.value)
            if isinstance(node, ast.Name) and node.id in ("pi", "e", "tau"):
                return getattr(math, node.id)
            if isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.UAdd, ast.USub)):
                return bounded(child(node.operand) * (-1 if isinstance(node.op, ast.USub) else 1))
            if isinstance(node, ast.BinOp):
                left, right = child(node.left), child(node.right)
                if isinstance(node.op, ast.Pow):
                    if abs(right) > 100:
                        raise ValueError("Exponents must be between -100 and 100.")
                    value = left ** right
                elif isinstance(node.op, ast.Add):
                    value = left + right
                elif isinstance(node.op, ast.Sub):
                    value = left - right
                elif isinstance(node.op, ast.Mult):
                    value = left * right
                elif isinstance(node.op, ast.Div):
                    value = left / right
                elif isinstance(node.op, ast.FloorDiv):
                    value = left // right
                elif isinstance(node.op, ast.Mod):
                    value = left % right
                else:
                    raise ValueError("Unsupported operator.")
                return bounded(value)
            functions = {name: getattr(math, name) for name in
                         ("sqrt", "sin", "cos", "tan", "log", "log10", "floor", "ceil")}
            functions.update(abs=abs, round=round, min=min, max=max)
            if (isinstance(node, ast.Call) and isinstance(node.func, ast.Name)
                    and node.func.id in functions and not node.keywords and 1 <= len(node.args) <= 4):
                return bounded(functions[node.func.id](*(child(n) for n in node.args)))
            raise ValueError("Use numbers, arithmetic, pi/e/tau, or supported math functions.")

        result = visit(tree.body)
        return "0" if result == 0 else str(result) if type(result) is int else format(result, ".12g")
    except (SyntaxError, RecursionError):
        raise ValueError("Incomplete or invalid expression.") from None
    except (ZeroDivisionError, OverflowError, TypeError):
        raise ValueError("Undefined operation or unsupported function arguments.") from None
    except ValueError as error:
        if str(error) == "math domain error":
            raise ValueError("The function is undefined for these arguments.") from None
        raise


def default_search():
    from gi.repository import Gio
    app = Gio.AppInfo.get_default_for_uri_scheme("https")
    executable = app.get_executable() if app else ""
    # No universal default-provider search API exists. These browsers expose
    # --search, which delegates the query to their active profile's provider.
    supported = Path(executable or "").name in {
        "zen", "zen-bin", "zen-browser", "firefox", "firefox-bin",
        "firefox-esr", "librewolf", "librewolf-bin", "waterfox", "waterfox-bin",
    }
    return {"available": supported, "name": app.get_display_name() if app else "Default browser",
            "executable": executable,
            "reason": "" if supported else "Default browser has no supported default-provider search interface."}


def search_web(query, spawn):
    if not isinstance(query, str) or not query.strip() or len(query) > 2048 or "\0" in query:
        raise ValueError("Enter a web search of 1–2048 characters.")
    browser = default_search()  # Re-read on activation, not a cached provider URL.
    if not browser["available"]:
        raise ValueError(browser["reason"])
    term = query.strip()
    # Gecko normalizes argv beginning with "-" as options before handling
    # --search. Whitespace keeps exclusion queries such as -site:example.com
    # a search term instead of an extra browser flag.
    spawn([browser["executable"], "--search", " " + term if term.startswith("-") else term])


def desktop_app(identifier):
    from gi.repository import GioUnix
    if not isinstance(identifier, str) or not identifier.endswith(".desktop") or any(c in identifier for c in "/\n\0"):
        raise ValueError("Invalid desktop application ID")
    app = GioUnix.DesktopAppInfo.new(identifier)
    if app is None or not app.should_show():
        raise ValueError("Application is no longer available")
    return app


def launch_desktop_action(identifier, action):
    app = desktop_app(identifier)
    if not isinstance(action, str) or action not in app.list_actions():
        raise ValueError("Application action is no longer available")
    # Native Gio action activation in a short-lived child, so launched apps
    # cannot inherit the shell's JSON protocol pipes. No shell, Exec parsing,
    # private flags guessed from app names, or persistent helper service.
    subprocess.run([sys.executable, "-B", str(Path(__file__).resolve()),
                    "--desktop-action", identifier, action],
                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, timeout=10, check=True)


if __name__ == "__main__":
    if len(sys.argv) != 4 or sys.argv[1] != "--desktop-action":
        raise SystemExit(2)
    app = desktop_app(sys.argv[2])
    if sys.argv[3] not in app.list_actions():
        raise SystemExit(2)
    app.launch_action(sys.argv[3], None)
