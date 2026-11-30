#!/bin/bash
# Live progress of a Town of Us: Mira start on the M1 (ssh host `m1`), from
# BepInEx's and Unity's logs. BepInEx reports no percentage, so this follows
# the milestones of a start and shows how far through them it is.
B='$HOME/Library/Containers/com.thejaysmith.BetterWhisky/Bottles/3762E13D-0EC2-47F5-8762-C1F38D179601'
G="$B/drive_c/Program Files (x86)/Steam/steamapps/common/Among Us Mods/townofus/game/BepInEx/LogOutput.log"
U="$B/drive_c/users/jason/AppData/LocalLow/Innersloth/Among Us/Player.log"

# pattern | percentage once reached | label
steps=(
    "Chainloader initialized|10|BepInEx started"
    "Cpp2IL finished|20|Game code read (Cpp2IL)"
    "Registered mono type Il2CppInterop|30|Interop ready"
    "Loading \[Reactor|40|Loading plugins"
    "Loading \[MiraAPI|50|MiraAPI"
    "Loading \[Town of Us Mira|60|Town of Us Mira"
    "Chainloader startup complete|70|All plugins loaded"
    "Installed [0-9]+ cosmetics|80|Cosmetics installed"
    "Auth with Steam|88|Signing in with Steam"
    "Platform Login is success|95|Signed in"
    "MainMenuManager|100|Main menu"
)
patterns=$(printf '%s\n' "${steps[@]}" | cut -d'|' -f1 | paste -sd'|' -)

while true; do
    out=$(ssh -o BatchMode=yes -o ConnectTimeout=5 m1 "bash -c '
        cat \"$G\" \"$U\" 2>/dev/null | grep -a -o -E \"$patterns\" | sort -u
        echo ===
        now=\$(date +%s); m=\$(stat -f %m \"$G\" 2>/dev/null || echo \$now); u=\$(stat -f %m \"$U\" 2>/dev/null || echo 0)
        [ \$u -gt \$m ] && m=\$u; echo idle=\$((now - m))
        P=\$(pgrep -f \"townofus.game.Among Us.exe\" | head -1)
        [ -n \"\$P\" ] && ps -o etime=,%cpu= -p \$P | awk \"{print \\\"game=\\\" \\\$1 \\\" cpu=\\\" \\\$2}\" || echo game=none
    '" 2>/dev/null)
    found=${out%%===*}; info=${out#*===}
    pct=0; label="Waiting for the game to start"
    for step in "${steps[@]}"; do
        p=${step%%|*}; rest=${step#*|}
        if printf '%s' "$found" | grep -q -E -- "$p"; then pct=${rest%%|*}; label=${rest#*|}; fi
    done
    idle=$(printf '%s' "$info" | sed -n 's/^idle=//p'); game=$(printf '%s' "$info" | grep -o 'game=[^ ]*' | cut -d= -f2)
    cpu=$(printf '%s' "$info" | grep -o 'cpu=[^ ]*' | cut -d= -f2)
    bar=$(printf '%*s' $((pct / 2)) '' | tr ' ' '#')
    note=""; [ "${idle:-0}" -gt 60 ] && [ "$game" != none ] && [ "$pct" -lt 100 ] && note="  <- no log activity for ${idle}s: possibly stuck"
    printf '\r\033[K[%-50s] %3d%%  %-28s game up %s, CPU %s%%, log idle %ss%s' \
        "$bar" "$pct" "$label" "${game:--}" "${cpu:--}" "${idle:--}" "$note"
    [ "$pct" -ge 100 ] && { printf '\nTown of Us reached the main menu.\n'; exit 0; }
    sleep 3
done
