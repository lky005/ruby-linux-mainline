#!/bin/sh
# L13 GPU devfreq boost verification: default simple_ondemand, cold-start glmark.
# Expected: job submission boosts GPU to 950MHz; no sched timeouts; idle drops back.
D=/sys/class/devfreq/13000000.gpu
RUN="runuser -u ruby -- env XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 LIBGL_DRIVERS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/dri __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263/mesa.json LD_LIBRARY_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu"

echo "=== kernel ==="
uname -a
echo "=== initial devfreq ==="
echo "gov=$(cat $D/governor) cur=$(cat $D/cur_freq) min=$(cat $D/min_freq) max=$(cat $D/max_freq)"
echo "=== reset to default governor/range ==="
echo simple_ondemand > $D/governor
echo 385000000 > $D/min_freq
echo 950000000 > $D/max_freq
sleep 1
echo "gov=$(cat $D/governor) cur=$(cat $D/cur_freq) min=$(cat $D/min_freq) max=$(cat $D/max_freq)"

echo "=== 6 cold-start glmark runs (default simple_ondemand) ==="
i=0; hits=0
while [ $i -lt 6 ]; do
  i=$((i+1))
  # Let the GPU go idle and the boost work release.
  sleep 2
  idle_before=$(cat $D/cur_freq)
  min_before=$(cat $D/min_freq)
  g0=$(dmesg 2>/dev/null | grep -c "gpu sched timeout")
  rm -f /tmp/gpub-freq.log
  ( while true; do cat $D/cur_freq >> /tmp/gpub-freq.log 2>/dev/null; sleep 0.05; done ) &
  sampler=$!
  score=$($RUN timeout 8 glmark2-es2-wayland -b :duration=1 2>&1 | grep -iE "Score" | tail -1)
  kill $sampler 2>/dev/null
  wait $sampler 2>/dev/null
  g1=$(dmesg 2>/dev/null | grep -c "gpu sched timeout")
  d=$((g1-g0)); hits=$((hits+d))
  freqs=$(sort -u /tmp/gpub-freq.log 2>/dev/null | tr '\n' ' ')
  echo "  run#$i idle_before=$idle_before min_before=$min_before timeout_delta=$d freqs_seen=[$freqs] $score"
done
echo "TOTAL timeout hits = $hits"

echo "=== post-run idle (wait 2s) ==="
sleep 2
echo "gov=$(cat $D/governor) cur=$(cat $D/cur_freq) min=$(cat $D/min_freq) max=$(cat $D/max_freq)"
echo "=== health ==="
echo "tainted=$(cat /proc/sys/kernel/tainted)"
dmesg 2>/dev/null | grep -iE "failed to update frequency from PM QoS|panfrost.*(error|fault)|gpu sched timeout" | tail -10
echo "=== trans_stat tail ==="
cat $D/trans_stat 2>/dev/null | tail -8
