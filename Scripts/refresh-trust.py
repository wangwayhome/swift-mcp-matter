#!/usr/bin/env python3
"""Build an app-local Matter trust store from the production CSA DCL over HTTPS."""
import base64
import concurrent.futures
import json
import os
from pathlib import Path
import re
import ssl
import subprocess
import tempfile
import datetime

BASE = "https://on.dcl.csa-iot.org/dcl/pki"
CD_ROOT = "97:E4:69:D0:C5:04:14:C2:6F:C7:01:F7:7E:94:77:39:09:8D:F6:A5"
DIRECTORY = Path.home() / "Library/Application Support/SwiftMCPMatter"


def get(path):
    return json.loads(subprocess.check_output([
        "/usr/bin/curl", "--disable", "--globoff", "--fail", "--silent", "--show-error", "--proto", "=https",
        "--max-time", "25", "--retry", "2", "--max-filesize", "1048576",
        f"{BASE}/{path}",
    ]))


def path_for(item):
    subject = item["subject"]
    key = item["subjectKeyId"]
    base64.b64decode(subject, validate=True)
    if not re.fullmatch(r"(?:[A-F0-9]{2}:){19}[A-F0-9]{2}", key):
        raise ValueError("Invalid certificate identifier")
    return f"{subject}/{key}"


def certificate(item):
    row, is_paa = item
    approved = get("certificates/" + path_for(row))["approvedCertificates"]["certs"]
    for cert in approved:
        if cert["subjectKeyId"] != row["subjectKeyId"] or cert["subject"] != row["subject"]:
            continue
        if cert["isRoot"] != is_paa:
            continue
        if not is_paa and cert["authorityKeyId"] != CD_ROOT:
            continue
        der = ssl.PEM_cert_to_DER_cert(cert["pemCert"].strip())
        if not 150 < len(der) < 8192:
            raise ValueError("Unexpected certificate size")
        return base64.b64encode(der).decode("ascii")
    raise ValueError("No matching approved certificate for " + row["subjectKeyId"])


def main():
    roots = get("root-certificates")["approvedRootCertificates"]["certs"]
    ca = next(row for row in roots if row["subjectKeyId"] == CD_ROOT)
    signers = get("child-certificates/" + path_for(ca))["childCertificates"]["certIds"]
    paas = [row for row in roots if row != ca]
    if not paas or not signers:
        raise ValueError("Empty list from DCL")
    print(f"Loading {len(paas)} production roots and {len(signers)} CD signing certificates", flush=True)
    entries = [(row, True) for row in paas] + [(row, False) for row in signers]
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        values = list(pool.map(certificate, entries))
    data = {
        "source": BASE,
        "updated": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "paa": values[:len(paas)], "cd": values[len(paas):],
    }
    DIRECTORY.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=DIRECTORY, delete=False) as target:
        json.dump(data, target)
    os.replace(target.name, DIRECTORY / "production-trust.json")
    print("Saved production-trust.json. Restart the local Matter controller.")


if __name__ == "__main__":
    main()
