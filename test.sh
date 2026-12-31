#!/bin/sh
# Runs every test, and says which lines none of them reaches.
exec binx test --coverage --min 100 "$@"
