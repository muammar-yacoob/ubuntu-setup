import base64
import json
import os

import functions_framework
from googleapiclient import discovery

# Auto-disable billing only when spend crosses this ABSOLUTE anomaly threshold.
# The budget's own 50/90/100% email alerts fire far below this. This is the
# catastrophe brake (the $133k-bug scenario), not a growth throttle.
KILL_THRESHOLD = float(os.environ.get("KILL_THRESHOLD_GBP", "150"))
PROJECTS = [p.strip() for p in os.environ.get("TARGET_PROJECTS", "").split(",") if p.strip()]
# Safety valve: set DRY_RUN=true to log intent without actually disabling billing.
DRY_RUN = os.environ.get("DRY_RUN", "false").lower() == "true"


@functions_framework.cloud_event
def killswitch(cloud_event):
    payload = base64.b64decode(cloud_event.data["message"]["data"]).decode("utf-8")
    msg = json.loads(payload)

    cost = float(msg.get("costAmount", 0) or 0)
    budget = float(msg.get("budgetAmount", 0) or 0)
    currency = msg.get("currencyCode", "")
    print(
        f"Budget notification: cost={cost} {currency}, budget={budget}, "
        f"kill_threshold={KILL_THRESHOLD}, dry_run={DRY_RUN}"
    )

    if cost < KILL_THRESHOLD:
        print(f"OK: cost {cost} < threshold {KILL_THRESHOLD}. No action.")
        return

    print(f"ALERT: cost {cost} >= threshold {KILL_THRESHOLD}. Target projects: {PROJECTS}")
    if DRY_RUN:
        print("DRY_RUN=true -> would disable billing but taking no action.")
        return

    billing = discovery.build("cloudbilling", "v1", cache_discovery=False)
    for proj in PROJECTS:
        name = f"projects/{proj}"
        try:
            res = billing.projects().updateBillingInfo(
                name=name, body={"billingAccountName": ""}
            ).execute()
            print(f"DISABLED billing on {proj}: {res}")
        except Exception as e:  # noqa: BLE001 - log and continue to next project
            print(f"FAILED to disable billing on {proj}: {e}")
