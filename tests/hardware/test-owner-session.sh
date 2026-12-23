#!/bin/bash
# The owner session checks itself; this file lets the test runner find that check.
exec bash "$(dirname "$0")/k114s-owner-session.sh" --self-test
