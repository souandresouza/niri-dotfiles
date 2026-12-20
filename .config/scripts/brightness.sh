#!/usr/bin/env bash
# Controla o brilho do painel (light; fallback brightnessctl).
#
# Persiste o nível ajustado e restaura no login (init).
# - com light: usa light -O/-I (estado nativo)
# - com brightnessctl: salva/restaura em $XDG_STATE_HOME/brightness/level
#
# Uso:
#   brightness.sh init      # login: restaura o último nível (ou 70% na 1ª vez)
#   brightness.sh up        # +BRIGHTNESS_STEP (padrão 10%)
#   brightness.sh down      # -BRIGHTNESS_STEP
#   brightness.sh max       # 100%
#   brightness.sh set 42    # nível exato, em %
#   brightness.sh get       # imprime o nível atual
set -u

STEP="${BRIGHTNESS_STEP:-10}"
INIT="${BRIGHTNESS_INIT:-70}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/brightness"
STATE_FILE="$STATE_DIR/level"

have_light() { command -v light > /dev/null 2>&1; }
have_brightnessctl() { command -v brightnessctl > /dev/null 2>&1; }

current_pct() {
    if have_light; then
        light -G 2> /dev/null | cut -d. -f1
        return
    fi
    if have_brightnessctl; then
        brightnessctl -m 2> /dev/null | cut -d, -f4 | tr -d '%'
    fi
}

save_level() {
    if have_light; then
        light -O > /dev/null 2>&1 || true
        return
    fi
    local pct
    pct="$(current_pct)"
    if [[ "$pct" =~ ^[0-9]+$ ]]; then
        mkdir -p "$STATE_DIR"
        printf '%s\n' "$pct" > "$STATE_FILE"
    fi
}

set_pct() {
    local target="$1"
    if have_light && light -S "$target" > /dev/null 2>&1; then
        save_level
        return 0
    fi
    if have_brightnessctl && brightnessctl -q set "${target}%" > /dev/null 2>&1; then
        save_level
        return 0
    fi
    return 1
}

case "${1:-get}" in
    init)
        # Restaura o último nível ajustado; sem estado salvo, usa o padrão.
        if have_light && light -I > /dev/null 2>&1; then
            exit 0
        fi
        if [[ -f "$STATE_FILE" ]]; then
            saved="$(tr -dc '0-9' < "$STATE_FILE" | head -c 3)"
            if [[ -n "$saved" ]]; then
                set_pct "$saved"
                exit 0
            fi
        fi
        # Sem estado salvo: aplica padrão (útil na 1ª vez). Só força se houver backend.
        if have_light || have_brightnessctl; then
            set_pct "$INIT"
        fi
        ;;
    up)
        if have_light && light -A "$STEP" > /dev/null 2>&1; then
            save_level
        elif have_brightnessctl && brightnessctl -q set "${STEP}%+" > /dev/null 2>&1; then
            save_level
        fi
        ;;
    down)
        if have_light && light -U "$STEP" > /dev/null 2>&1; then
            save_level
        elif have_brightnessctl && brightnessctl -q set "${STEP}%-" > /dev/null 2>&1; then
            save_level
        fi
        ;;
    max)
        set_pct 100
        ;;
    set)
        if ! [[ "${2:-}" =~ ^[0-9]+$ ]]; then
            echo "uso: $0 set <0-100>" >&2
            exit 1
        fi
        set_pct "$2"
        ;;
    get)
        current_pct
        ;;
    *)
        echo "uso: $0 {init|up|down|max|set <0-100>|get}" >&2
        exit 1
        ;;
esac
