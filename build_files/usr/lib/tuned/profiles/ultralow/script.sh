#!/bin/sh
# park the P-cores and LP E-cores while the ultralow profile is active; tuned
# calls this with "start" when the profile loads and "stop" when it unloads.
# cpu0 is the boot CPU; parking it works but is the most likely thing to hit a
# platform quirk - unpark it first (remove "0") if suspend or IRQs misbehave
PARK_CPUS="0 1 2 3 12 13"

case "$1" in
start) value=0 ;;
stop) value=1 ;;
*) exit 0 ;;
esac

for cpu in $PARK_CPUS; do
    # writing the state a core is already in fails; that is not an error here
    echo $value > /sys/devices/system/cpu/cpu$cpu/online 2>/dev/null
done
exit 0
