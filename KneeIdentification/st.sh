#!/bin/sh
# build + self-test helper
cd "$(dirname "$0")"
~/lazarus-4.2-0/lazarus/lazbuild KneeIdentification.lpi > build.log 2>&1 || { grep -E "Error|Fatal" build.log; exit 99; }
grep -E "unit1.pas|KneeData.pas" build.log | grep -E "Warning|Error" 
./KneeIdentification --selftest "../passsive2 (1).DAT" 2>/dev/null
