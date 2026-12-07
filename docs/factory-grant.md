# Engineering factory source-only grant

This grant covers source delivery in this repository under its existing repository and owner rules. The authorized actor is the **CEW follow-up drain** and the issue lanes it starts. Read this file from the authenticated default branch before selection or source work. If it is absent or the drain's governing contract excludes this repository, stop. Removing this file from the default branch revokes this repository grant.

## Allowed actions

- Select open, unparked issues within approved scope. Record missing binary acceptance criteria and retire issues only with evidence of their disposition.
- Prepare source, tests and documentation from the fresh default branch and deliver them through a PR under the [repository guidance](../AGENTS.md). Follow the repository's ownership, admission and stop conditions.
- Require a completed hosted Codex review or the eligible fallback below. Require [Hardware-free replicas](../.github/workflows/replica.yml) and any applicable release-source checks on the exact PR head. Hold for missing or failed required evidence or open blocking findings, including where GitHub provides no branch protection. When repository policy and the drain contract permit agent merge, use the repository's required merge with an exact-head match.
- When provider evidence shows that hosted Codex review could not complete because of quota or a service failure, use the [independent source-review fallback](https://github.com/Revotech-Networks/codex-engineering-workflows/blob/main/skills/revotech-engineering/references/judgment-contract.md#hosted-review-is-the-source-review) on the exact PR head. Record the provider failure and retain the fresh independent review on the PR as the review of record. Resolve blocking findings from any completed review. All required security review, CI, local proof, merge authority and live approval conditions still apply.

## Live work and stop conditions

- Stop for anything outside approved source scope or requiring a protected authority decision, including new dependencies, credentials, providers, destinations, privileges, spend, production data changes or an Assured implementation.
- The device owner and bring-up maintainer own hardware checks, bundle promotion, boot entry changes and installation. Stop for hardware or firmware writes, build publication, reboot, or changes to the existing boot and promotion controls. Use the [subsystem matrix](matrix.md) to identify hardware evidence required for closure.
- When a done-check needs live evidence, leave the issue open, name the live owner on it and omit PR closing keywords. Close only after that owner confirms the result.

## Owner decisions

On 2026-12-01 Chris chose **“Yes, all 13 now, source only”**, approving this repository for the source-only grant. Verdict `4e7e037e-0428-4c51-8e8d-02cf8e632013`.

On 2026-12-07 Chris removed the factory's process guardrails in his own T3 app: passing CI plus one review, the hosted review or the fallback-ladder review when the hosted one is limited, is enough to merge. This adds the fallback above to this grant.
