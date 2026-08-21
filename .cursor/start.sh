#!/usr/bin/env bash
# Per-boot startup for CAD-Recode: bring up a virtual X display so Open3D's
# offscreen renderer in demo.ipynb can capture images on a headless CPU VM.
# Idempotent: does nothing if an X server already owns display :99.
set -euo pipefail

DISPLAY_NUM=99
if [ ! -e "/tmp/.X${DISPLAY_NUM}-lock" ]; then
  Xvfb ":${DISPLAY_NUM}" -screen 0 1024x768x24 >/tmp/xvfb.log 2>&1 &
  # Wait briefly for the display to become available.
  for _ in $(seq 1 20); do
    if DISPLAY=":${DISPLAY_NUM}" xdpyinfo >/dev/null 2>&1; then
      break
    fi
    sleep 0.5
  done
fi

echo "Xvfb is available on display :${DISPLAY_NUM}"
