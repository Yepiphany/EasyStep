"""Mint a short-lived credential for a personal Debug build. Never log request/response bodies."""
import http.client
import json
from pathlib import Path
import re
import sys

def main():
    source, target = map(Path, sys.argv[1:])
    for line in source.read_text().splitlines():
        match = re.fullmatch(r"""\s*(?:export\s+)?QWEN_API_KEY\s*=\s*['"]?([^\s'"]+)['"]?\s*""", line)
        if match:
            break
    else:
        return
    connection = http.client.HTTPSConnection("dashscope.aliyuncs.com", timeout=7)
    try:
        connection.request("POST", "/api/v1/tokens?expire_in_seconds=1800",
                           headers={"Authorization": "Bearer " + match[1]})
        response = connection.getresponse()
        if response.status == 200:
            value = json.loads(response.read(16384))
            if value["token"].startswith("st-") and isinstance(value["expires_at"], int):
                target.write_text(json.dumps({"token": value["token"], "expires_at": value["expires_at"]}))
                return
    except (OSError, http.client.HTTPException, ValueError, KeyError, AttributeError, TypeError):
        pass
    finally:
        connection.close()
    print("warning: Could not obtain a Qwen temporary token. Local guidance remains available.")

if __name__ == "__main__":
    main()
