"""Stand-in of a missing requests module for the test of deploy/slack-notification.py (see ../test.sh)."""
raise ImportError("No module named 'requests'")
