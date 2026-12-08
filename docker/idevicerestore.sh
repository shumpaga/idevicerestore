#!/bin/bash
set -e

usbmuxd &

exec idevicerestore "$@"
