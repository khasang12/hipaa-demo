import os

AFTER = os.environ.get("SECURITY_MODE", "before") == "after"
