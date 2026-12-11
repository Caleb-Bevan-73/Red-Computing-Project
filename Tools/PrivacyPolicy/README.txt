Red Computing privacy-policy release checks

Authoritative English source
Documentation/AppStore/Privacy-2026-12-10/PolicyDraft.json is FINAL despite its historical filename. The approved release is effective December 11, 2026. PrivacyPolicyDraft.txt and PublishReady/privacy.html contain the same approved policy. Do not rewrite or translate legal wording while changing layout.

App content and MVVM
Red Computing/Models/PrivacyPolicy.json is a byte-for-byte copy of that approved JSON and the only bundled policy content. PrivacyPolicy decodes/validates it using Bundle.main; PrivacyPolicyViewModel owns loading/failure state and ordered immutable reading rows; PrivacyPolicyView composes native text and system links. KnowledgeView provides a permanent NavigationLink below its introduction in the existing Learn stack. This entry is outside all search/filter/empty-result/onboarding conditions.

The app does not load policy text from a website. The website link is optional and opens the exact public HTTPS address with native Link behavior; email is derived from the approved public contact and delegated with mailto. No local developer paths or raw decoding errors appear in the reader. Missing bundled content shows an explicit unavailable state plus website action, and must fail release verification.

Synchronization for an owner-approved revision
1. Obtain approved English policy and metadata, including effective date. Resolve any substantive behavior/content conflict with the owner before changing either.
2. Update the authoritative source files and owner-managed public policy together. This tool never publishes them or makes legal revisions.
3. Copy approved JSON bytes to the app resource; preserve ordered sections/paragraphs and confirm target membership. Do not copy the documentation folder, history, reports, or historical draft files into the app.
4. After approval, update the pinned resource fingerprint in PrivacyPolicyTests and any intentionally date-specific assertions/validator metadata. A changed fingerprint is a review gate, not a reason to approve new wording automatically.
5. Download the exact public page using normal TLS and run the check against the actual freshly built app product. Compare the native rendered content and run focused model/navigation/accessibility checks on phone/tablet. Record exact source and limitations in project history/index.

Run from the project root:
  curl --fail --location --proto '=https' --tlsv1.2 -o /tmp/red-computing-policy.html https://caleb-bevan-73.github.io/Red-Computing-Project/privacy.html
  python3 Tools/PrivacyPolicy/verify_policy.py --live-file /tmp/red-computing-policy.html --built-app 'PATH TO THE ACTUAL BUILT APP.app'

The app path is a developer-provided verification input, never an app runtime path or bundled value. Use the current build log's actual CopyResource destination if Xcode's settings tool does not expose computed product-directory macros. Omitting --built-app or --live-file intentionally limits the check; its JSON reports which were checked. Successful source-only validation does not prove target bundling or device behavior.

The check compares approved metadata and every ordered HTML heading/paragraph, exact JSON resource bytes, optional downloaded live HTML, and optional built-app bytes; rejects internal document names in the built app. It does not certify App Review, privacy labels, provider operations, human VoiceOver, physical devices, or website/email availability beyond the checks actually run. No archive/upload/submission/commit/push is part of this tool.
