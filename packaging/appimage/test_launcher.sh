#!/usr/bin/env bash
# Tests the launcher's pure parts: the update decision (older, same, newer,
# test builds), the Proton order and the frame rate summary.
set -u
LEONUESEN_SOURCE_ONLY=1 . "$(dirname "$0")/AppRun.sh"
fail=0
check() { # installed latest expected(yes/no)
	if version_newer "$1" "$2"; then got=yes; else got=no; fi
	if [[ "$got" == "$3" ]]; then echo "ok   $1 -> $2: update=$got"; else echo "FAIL $1 -> $2: update=$got, want $3"; fail=1; fi
}
check v0.1.0 v0.1.0 no
check v0.1.0 v0.1.1 yes
check v0.1.1 v0.1.0 no
check v0.1.0 v0.2.0 yes
check v0.9.0 v0.10.0 yes
check v1.0.0 v0.99.99 no
check v0.1.0-test.1 v0.1.0-test.2 yes
check v0.1.0-test.2 v0.1.0-test.1 no
check v0.1.0-test.9 v0.1.0-test.10 yes
check v0.1.0-test.7 v0.1.0 yes
check v0.1.0 v0.1.0-test.7 no
check v0.1.0 v0.1.1-test.1 yes
check v0.1.0-3-gabc1234 v0.1.0 yes
check v0.1.0-3-gabc1234 v0.1.0-test.1 yes
check v0.2.0-3-gabc1234 v0.1.9 no
check garbage v0.0.1 yes
[[ "$(version_label v0.3.3-test.7)" == "v0.3.3 test 7" ]] && echo "ok   label" || { echo "FAIL label"; fail=1; }

# Proton order: Experimental first, then GE-Proton (newest first), then the rest.
T="$(mktemp -d)"
for p in "common/Proton 9.0 (Beta)" "common/Proton - Experimental" "common/Proton 11.0" "tools/GE-Proton10-4" "tools/GE-Proton10-25" "common/NoWine"; do
	mkdir -p "$T/$p/files/bin"
	printf '#!/bin/sh\n' >"$T/$p/proton"
	chmod 755 "$T/$p/proton"
	[[ "$p" == *NoWine ]] || { printf '#!/bin/sh\n' >"$T/$p/files/bin/wine"; chmod 755 "$T/$p/files/bin/wine"; }
done
got="$(proton_candidates "$T/common" "$T/tools" | sed "s|$T/||" | tr '\n' '|')"
want="common/Proton - Experimental|tools/GE-Proton10-25|tools/GE-Proton10-4|common/Proton 11.0|common/Proton 9.0 (Beta)|"
if [[ "$got" == "$want" ]]; then
	echo "ok   proton order: $got"
else
	echo "FAIL proton order: $got (want $want)"; fail=1
fi
[[ "$(proton_dir "$T/common/Proton 11.0/proton")" == "$T/common/Proton 11.0" && "$(proton_dir "$T/common/Proton 11.0/")" == "$T/common/Proton 11.0" ]] \
	&& echo "ok   proton_dir" || { echo "FAIL proton_dir"; fail=1; }

# Frame rate summary from vkback's live lines.
{
	echo "vkback live: translator x"
	echo "vkback live: 10.0 fps, 100.0 ms/frame median (40.0 ms/frame recording and submitting lists) | lists run 1"
	echo "vkback live: 30.5 fps, 32.8 ms/frame median (12.0 ms/frame recording and submitting lists) | lists run 2"
	echo "vkback live: 20.0 fps, 50.0 ms/frame median (20.0 ms/frame recording and submitting lists) | lists run 3"
} >"$T/vk.log"
got="$(fps_summary "$T/vk.log")"
[[ "$got" == "3 lines, median 20.0 fps (lowest 10.0, highest 30.5)" ]] && echo "ok   fps summary: $got" || { echo "FAIL fps summary: $got"; fail=1; }
[[ "$(fps_summary "$T/none.log")" == "no frame rate lines" ]] && echo "ok   fps summary without lines" || { echo "FAIL fps summary without lines"; fail=1; }
rm -rf "$T"
exit $fail
