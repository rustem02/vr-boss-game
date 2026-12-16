#!/usr/bin/env bash
# Запуск Godot для тестов и сборки без шлема: никаких окон и ожиданий.
#   - OpenXR выключен (--xr-mode off), если не задан -x;
#   - жёсткий таймаут (по умолчанию 300 с), процесс снимается, если повис;
#   - полный лог — в файл, на экран — только полезное (без шума об утечках при выходе).
#
#   tools/gd.sh [-t секунды] [-x] [-l лог] [-q] -- <аргументы godot>
#   tools/gd.sh -t 120 -- --headless -s test/d_castle.gd
#   tools/gd.sh -- --resolution 1600x900 -s res://test/room_shots.gd -- r1 all
#   tools/gd.sh -t 900 -- --headless --export-debug "Meta Quest" build/final-boss-quest3.apk
#
#   -x  запустить с OpenXR (шлем через Link)   -q  не печатать лог, только итог
#   Окно «OpenXR was requested but failed to start» отключено в project.godot (xr/openxr/startup_alert=false).
#   GODOT=путь/к/godot.exe — другой Godot (по умолчанию портативный 4.7.2 рядом с репозиторием)
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
gd="${GODOT:-$here/../../tools/godot/Godot_v4.7.2-stable_win64_console.exe}"
t=300; xr=0; log=""; quiet=0
while [ $# -gt 0 ]; do
	case "$1" in
		-t) t="$2"; shift 2 ;;
		-x) xr=1; shift ;;
		-l) log="$2"; shift 2 ;;
		-q) quiet=1; shift ;;
		--) shift; break ;;
		*) break ;;
	esac
done
[ -x "$gd" ] || { echo "gd.sh: нет Godot: $gd" >&2; exit 2; }
[ -n "$log" ] || log="${TMPDIR:-/tmp}/gd_$(date +%H%M%S)_$$.log"
xrarg=(); [ "$xr" = 1 ] || xrarg=(--xr-mode off)
# Экспорт APK: Gradle без фонового демона. Демон наследует вывод консольного Godot, и тот ждёт его закрытия
# часами уже после «[ DONE ] export». Без демона Gradle сам завершается вместе со сборкой.
case " $* " in *" --export-"*) export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.daemon=false" ;; esac
start=$(date +%s)
timeout --kill-after=10 "$t" "$gd" "${xrarg[@]}" --path "$here" "$@" > "$log" 2>&1
code=$?
# шум движка при выходе (утечки, незакрытые ресурсы) и пустые строки
noise='RID|leak|Leaked|PagedAllocator|never freed|resources still in use|GL ID|instance_notify_deleted|^\s*at: (~|cleanup|clear)|^\s*$|xr/openxr/extensions/hand_tracking'
[ "$quiet" = 1 ] || grep -vE "$noise" "$log" | grep -vE "^Godot Engine|^OpenXR:|OpenXR was requested|HMD was not detected|Check logged errors|Windows Mixed Reality|Godot will start in normal mode|initialize_openxr_module|get_setting_with_override"
errs=$(grep -c "SCRIPT ERROR" "$log")
if [ "$code" = 124 ] || [ "$code" = 137 ]; then
	echo "gd.sh: ТАЙМАУТ ${t} с — процесс снят (лог: $log)"
else
	echo "gd.sh: код $code, $(( $(date +%s) - start )) с, SCRIPT ERROR: $errs (лог: $log)"
fi
exit "$code"
