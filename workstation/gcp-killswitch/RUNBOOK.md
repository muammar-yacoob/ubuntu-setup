# GCP Billing Kill-Switch — Runbook

Billing account: **013516-03B371-FE73BB (QuickPeak, GBP)**
Host project: **quickpeek-480915** | Region: **europe-west2**
Function: **billing-killswitch** (Gen2) | Topic: **billing-killswitch**
Runtime SA: killswitch-sa@quickpeek-480915.iam.gserviceaccount.com (Billing Account Administrator)

## What it does
Budget publishes cost updates to Pub/Sub several times a day. The function disables
billing on ALL 5 projects if reported spend >= KILL_THRESHOLD_GBP (currently 150).
Email alerts at 50/90/100% + forecast fire far below that, at £20.

Targets: quickpeek-480915, post-bird-485008, spark-ai-groq, spark-stripe, full-house-482817

## IF IT TRIPS — re-enable billing on a project
    gcloud billing projects link <PROJECT_ID> --billing-account=013516-03B371-FE73BB
(Do this for each disabled project. spark-stripe = SparkPay prod, relink first.)

## Change the kill threshold (no redeploy needed)
    gcloud run services update billing-killswitch --region=europe-west2 \
      --project=quickpeek-480915 --update-env-vars=KILL_THRESHOLD_GBP=300

## Arm/disarm without deleting (dry-run logs intent, disables nothing)
    gcloud run services update billing-killswitch --region=europe-west2 \
      --project=quickpeek-480915 --update-env-vars=DRY_RUN=true   # disarm
    ...--update-env-vars=DRY_RUN=false                            # re-arm

## Safe test (below threshold = no action)
    gcloud pubsub topics publish billing-killswitch --project=quickpeek-480915 \
      --message='{"costAmount":3.5,"budgetAmount":20,"currencyCode":"GBP"}'
    gcloud functions logs read billing-killswitch --gen2 --region=europe-west2 \
      --project=quickpeek-480915 --limit=20

## Remove entirely
    gcloud functions delete billing-killswitch --gen2 --region=europe-west2 --project=quickpeek-480915
    gcloud pubsub topics delete billing-killswitch --project=quickpeek-480915

## LIMITATION
GCP cost data lags hours (no real-time hard cap exists). This bounds catastrophic
runaway but is not instantaneous. It is a brake, not a fuse.
