# Auto-sync CLI proxy environment variables with Windows Clash Verge (WSL2 mirrored mode)
# - When Clash Verge is running (127.0.0.1:7897 reachable): export HTTP/HTTPS proxy vars
# - When Clash Verge is closed: unset proxy vars to fall back to system/direct

_CLASH_PROXY_MANUAL_OVERRIDE=0
_CLASH_PROXY_HOST="${CLASH_PROXY_HOST:-127.0.0.1}"
_CLASH_PROXY_PORT="${CLASH_PROXY_PORT:-7897}"
_CLASH_NO_PROXY="localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"
_CLASH_PROXY_LAST_CHECK=-999

_clash_proxy_url() {
    echo "http://${_CLASH_PROXY_HOST}:${_CLASH_PROXY_PORT}"
}

_clash_port_open() {
    timeout 0.08 bash -c "exec 3<>/dev/tcp/${_CLASH_PROXY_HOST}/${_CLASH_PROXY_PORT}" 2>/dev/null
}

_clash_set_proxy_env() {
    local url="$1"
    export HTTP_PROXY="$url"
    export HTTPS_PROXY="$url"
    export http_proxy="$url"
    export https_proxy="$url"
    export NO_PROXY="$_CLASH_NO_PROXY"
    export no_proxy="$_CLASH_NO_PROXY"
}

_clash_clear_proxy_env() {
    unset HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy
}

sync_clash_proxy() {
    local force="${1:-0}"
    if [ "$_CLASH_PROXY_MANUAL_OVERRIDE" -eq 1 ] && [ "$force" -ne 1 ]; then
        return 0
    fi
    if [ "$force" -eq 1 ]; then
        _CLASH_PROXY_MANUAL_OVERRIDE=0
    elif [ $((SECONDS - _CLASH_PROXY_LAST_CHECK)) -lt 3 ]; then
        return 0
    fi
    _CLASH_PROXY_LAST_CHECK=$SECONDS

    if _clash_port_open; then
        _clash_set_proxy_env "$(_clash_proxy_url)"
    else
        _clash_clear_proxy_env
    fi
}

proxy-on() {
    local url="${1:-$(_clash_proxy_url)}"
    _CLASH_PROXY_MANUAL_OVERRIDE=1
    _clash_set_proxy_env "$url"
    echo "[Proxy] Manually enabled: $url"
}

proxy-off() {
    _CLASH_PROXY_MANUAL_OVERRIDE=1
    _clash_clear_proxy_env
    echo "[Proxy] Manually disabled (direct)"
}

proxy-sync() {
    sync_clash_proxy 1
    proxy-status
}

proxy-status() {
    local listening="False"
    if _clash_port_open; then
        listening="True"
    fi
    local auto_sync="True"
    if [ "$_CLASH_PROXY_MANUAL_OVERRIDE" -eq 1 ]; then
        auto_sync="False"
    fi
    echo "ClashListening : $listening"
    echo "TargetProxy    : $(_clash_proxy_url)"
    echo "HTTP_PROXY     : ${HTTP_PROXY:-}"
    echo "HTTPS_PROXY    : ${HTTPS_PROXY:-}"
    echo "NO_PROXY       : ${NO_PROXY:-}"
    echo "AutoSync       : $auto_sync"
}

# Initial sync on shell startup
sync_clash_proxy 1

# Keep synced dynamically when Clash Verge is opened or closed mid-session
if [[ -n "${BASH_VERSION:-}" ]]; then
    case ";${PROMPT_COMMAND:-};" in
        *";sync_clash_proxy;"*) ;;
        *)
            if [[ -n "${PROMPT_COMMAND:-}" ]]; then
                PROMPT_COMMAND="sync_clash_proxy; ${PROMPT_COMMAND}"
            else
                PROMPT_COMMAND="sync_clash_proxy"
            fi
            ;;
    esac
fi
