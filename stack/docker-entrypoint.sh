#!/bin/sh
set -e

if [ "${EXECUTABLE_NAME}" = "" ]; then echo "ARG EXECUTABLE_NAME is empty"; exit 1; fi
if [ ! -x "/app/${EXECUTABLE_NAME}" ]; then echo "invalid executable '/app/${EXECUTABLE_NAME}'"; exit 1; fi

# Run command with node if the first argument contains a "-" or is not a system command.
# help is a valid bash command, so `command -v help` returns 0, hence the additional check for "help".
# The last part inside the "{}" is a workaround for the following bug in ash/dash:
# https://bugs.debian.org/cgi-bin/bugreport.cgi?bug=874264
if [ "${1#-}" != "${1}" ] || [ "${1}" = "help" ] || [ -z "$(command -v "${1}")" ] || { [ -f "${1}" ] && ! [ -x "${1}" ]; }; then
  set -- "/app/${EXECUTABLE_NAME}" "$@"
fi

exec "$@"
