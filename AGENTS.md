# Red Computing project instructions

The user approved these rules on 2026-12-04. Apply them to this project unless the user explicitly changes them. Read PROJECT_HISTORY.txt and DOCUMENTATION_INDEX.txt when resuming work.

## Instructions and scope

- Read the entire user prompt and accompanying logs before making decisions. Treat periodic context updates as evidence for the active task.
- Limit changes to the requested scope.
- Identify conflicting requests before taking the affected action, explain the conflict, and ask for direction. Clarify unclear or inconsistent logic when it materially affects implementation.
- Do not guess requirements the user has said they will provide.

## Mandatory MVVM architecture

- Use Model–View–ViewModel throughout the project.
- Put data and domain rules in models and supporting services, presentation logic in view models, and interface composition in views.
- Do not make view models containers for every responsibility.
- Work toward an MVVM-compatible solution first. Explain unresolved architectural conflicts and ask the user before deviating from MVVM.

## Code quality and verification

- Write clean, readable, maintainable, modern Swift appropriate to the supported platforms.
- Avoid unexplained workarounds, unnecessary abstractions, obsolete patterns, and unrelated additions.
- Examine edge cases and verify changes with appropriate diagnostics, builds, and tests. Report what was actually verified and any limitations.
- Explain meaningful technical choices and tradeoffs.

## Transparency and documentation

- Give concise progress updates during substantial work: what is being done, why, findings, and uncertainty.
- Distinguish facts, assumptions, proposals, and completed actions. Do not invent APIs, citations, results, or explanations.
- Acknowledge meaningful mistakes and correct them. Explain code in simpler terms when requested.
- Use relevant available tools and official Swift and Apple framework documentation. Verify unfamiliar or changing APIs before relying on them.
- Keep DOCUMENTATION_INDEX.txt organized and expand it as relevant topics arise. Connect references to implementation decisions where useful.

## Durable context

- Keep PROJECT_HISTORY.txt current with user requests, substantive questions and answers, decisions, changes and reasons, verification, and unresolved issues. Record initial requests and later corrections accurately.
- Record project-relevant actions, including research and inspection, at a useful level of detail; summarize repetitive tool calls without losing their purpose or findings.
- Preserve enough context for another chat to resume. Do not assume future chats retain this conversation.
- Flag context limitations when apparent and keep handoff information current. Advance notice of automatic context reduction cannot be guaranteed.
- Documentation research is ongoing; do not claim exhaustive reading or perfect retention.

## Current status

The working agreement is approved. Filters and Contextual Search are implemented; mandatory MVVM and storage/sharing/catalog/accessibility behavior remain. Read PROJECT_HISTORY.txt, DOCUMENTATION_INDEX.txt, Documentation/FiltersReview.txt and FiltersImplementation.txt before resuming; earlier review documents retain prior findings. Follow-up review independently verified113 passing model executions/110 functions despite an empty MCP summary; fresh related phone10/10 passes. Focused tablet audit passes and final normal/AX5 numeric batch2/2 passes across documented batches. Earlier tablet failures reveal native input-assistant Keyboard→Show Keyboard menu; test-only readiness/failure captures added with actual keyboard/value/result assertions retained. Final passing runs did not exercise that recovery branch: positive edge-path verification remains pending, not permanently resolved. No app-code change or new audit exclusion. Closing BuildProject10.626s passes, Navigator0, all69 source diagnostics0 after retrieval rechecks; raw metadata and simulator AX warnings remain. Original Red Computing/iPhone18ProMax restored without developer-workspace launch. Typed filter extension/units/missing/cache contracts, measured efficiency comments, evidence and next-feature checklist are documented. Human assistive-technology/physical-device/hardware-keyboard, broader layouts and rendered-workload/memory/energy checks remain. Await user feedback; no unspecified next feature is authorized.
