#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
LUA_BIN="${LUA_BIN:-lua5.1}"

# Compile addon files without executing WoW-dependent initialization.
for source in Whatevr*.lua; do
  LUA_SOURCE="${source}" "${LUA_BIN}" -e 'assert(loadfile(os.getenv("LUA_SOURCE")))'
done

# Each test gets a fresh interpreter so fake WoW globals cannot leak.
tests=(tests/*_test.lua)
for test in "${tests[@]}"; do
  echo "Testing ${test}"
  "${LUA_BIN}" "${test}"
done
echo "Passed ${#tests[@]} test files."

"${PYTHON_BIN:-python3}" -m unittest discover -s tests -p '*_test.py'
