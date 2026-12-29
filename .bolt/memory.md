# Project memory

## Product intent & audience

- Video platform with a reward/earning system; users watch, like, and favorite videos to earn rewards.
- Users can withdraw earned rewards; withdrawal page shows available balance and a withdrawal form.
- UI is in French; formal register ("vous").
- Currency is XOF (West African CFA franc); regional financial / mobile-money context.
- Certification flow: user pays a tax code fee → admin manually certifies the account → user can proceed.
- Withdrawal flow: user enters amount → passes through multiple code steps (taxe/réseau, hébergement, frais, mise à jour) → request sent to admin for validation → success state « Votre retrait est en cours de validation ».
- Profile page includes a « Historique des retraits » button opening a modal listing past withdrawals, newest first.
- Account formulas/plans exist (Standard, Premium, MasterClass) with different features.
- Admin ecosystem exists with multiple admin accounts; primary admin account is `ihssaneassani4@gmail.com`.
- Admin management: search interfaces (by IDA/user ID number, plus email — see constraints). Tapping an admin's email displays that admin's account with « Désactiver le compte » / « Réactiver le compte » actions.
- Deactivated admins are blocked from the admin panel: silent logout on deactivation, login fails with generic « Veuillez réessayer. »

## Brand personality & voice

- UI copy in French; formal, directive phrasing for refusal/blocking states.
- Explanatory tone for certification, verification, and history notices.
- Generic, non-revealing error messages used for failures; masking is intentional.

## Visual design & UX direction

- Built with Vite + React.
- Withdrawal page structure: available balance → withdrawal form → code steps (taxe, hébergement, frais, mise à jour); video engagement stats removed from this page.
- Withdrawal amount field shows range « Minimum : 1 500 000 XOF — Maximum : 100 000 000 XOF »; the field's placeholder/example shows the minimum (1 500 000 XOF), not the account balance.
- « Retrait obligatoire » blocking screen when balance reaches the formula's limit, blocking video playback until withdrawal.
- Certification screen: fee line shows cost with amount in bold; « Continuer » disabled until `profile.is_certified`, with waiting message; app polls certification status every 5 seconds so button auto-enables.
- Amounts formatted with thousands space separator and currency suffix (e.g., `35 580 XOF`).
- Certification badge: small discreet blue checkmark next to user names when `profile.is_certified`.
- Withdrawal history modal entries: amount (XOF), payment method, phone number (Mobile Money), date/time, city, country, status (en attente / validé / refusé).
- Bank-account withdrawals: hide phone number, show « retrait vers un compte bancaire » label, blue notice about possible delays; « Compte bancaire » always available among payment methods.
- Admin emails in existing search results are tappable, opening that admin's account view with activate/deactivate controls.
- Email-search refusal message for non-primary admins: « La recherche par adresse e-mail n'est pas disponible. Utilisez un numéro d'identification. »
- Admin account creation form never hints at required criteria; invalid submission shows only « Impossible de créer ce compte. Vérifiez vos informations. »
- Deactivation: no dedicated blocked-account screen; silent logout then generic login error.

## Decisions, constraints & rationale

- Framework: `vite-react`; build must pass after changes.
- Two distinct withdrawal thresholds, deliberately separate:
  - « Retrait obligatoire » limit is **per account formula**: Standard = 2 500 000 XOF, Premium = 5 500 000 XOF, MasterClass = 10 000 000 XOF.
  - Withdrawal amount range in the form: **minimum 1 500 000 XOF, maximum 100 000 000 XOF** (user-mandated update; minimum corrected from the earlier 1 500 500, aligned in the database for all accounts including previously approved ones).
- Withdrawal amount field example/placeholder must show the minimum (1 500 000 XOF), not the user's balance (user-mandated).
- **Network tax amount is differential per approver (user-mandated, applied):** accounts approved by the primary admin (`ihssaneassani4@gmail.com`) pay **24 845 XOF**; accounts approved by any other admin keep **63 845 XOF**. The amount is resolved server-side (DB function), not just at display, so it cannot be bypassed. Historical approvals by the primary admin count. Scoped strictly to the tax price only.
- Certification « Continuer » gated on `profile.is_certified`; polling interval 5 seconds.
- Withdrawal amount: send exactly the user-entered amount to admin; do not subtract fees before submission (fees pre-validated via the code steps).
- Admin management: no separate section; email clickable in existing search results opens that admin's account with deactivate/reactivate. Do not touch user accounts or any other accounts.
- Deactivation rules: only the primary admin may deactivate; primary admin and one's own account cannot be deactivated; at least one active admin always preserved.
- Deactivation UX: silent disconnection, generic error at the password step, so deactivation is not revealed.
- Email search restricted to the primary admin (UI message plus database-level enforcement); others use ID numbers only.
- **Admin account creation confidentiality (user-mandated):** criteria are confidential; the form must never reveal, hint at, or explain them. Generic refusal errors only. Confidential validation runs server-side. Permanent rule (« never divulge »).
- All other user flows (ID-number search, approval, certification, suspension, withdrawal codes) untouched by admin-management work.

## Open questions & assumptions

- Certification cost (35 580 XOF) may be placeholder or configurable; source of truth unconfirmed.
- Whether formula-based « Retrait obligatoire » limits are hardcoded or configurable is unconfirmed.
- How the new 100 000 000 XOF maximum interacts with formula-based « Retrait obligatoire » limits (Standard max 2 500 000) is unconfirmed.
- Localization strategy (French-only vs. multi-language) unconfirmed.
- How video engagement translates to earnings/rewards is unconfirmed.
- Admin certification and withdrawal-validation interfaces/locations unconfirmed.
- Exact fee deduction logic beyond the network-tax resolution (server vs. client for other steps) unconfirmed.
- Withdrawal history data source and status value semantics unconfirmed.
- Bank transfer delay notice is presentational; actual handling/SLA unconfirmed.
- Mechanism enforcing admin deactivation (session revocation details) only partially known.
- Where admin accounts, roles, and account formulas are stored unconfirmed.
- Full list of formulas/plans beyond the three known ones unconfirmed.
- Exact nature of the confidential admin-creation criteria is deliberately undocumented (by user request); treat as unknown by design.