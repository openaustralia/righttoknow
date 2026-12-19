# Two factor authentication is open to everyone, and recovery is a manual reset

Right To Know turns on the host's two factor authentication (issue #1198) with
three decisions that a future maintainer might want to change without knowing
why they were made.

**Open to everyone, not required of anyone.** Any account can enrol from its
profile. We leave `AdminController.require_two_factor_auth` at its default
(false), so administrators are not forced to enrol and an administrator who
never enrols stays on a password alone. WhatDoTheyKnow sets that attribute to
true (`AdminController.require_two_factor_auth` in `lib/controller_patches.rb` of
mysociety/whatdotheyknow-theme). This was chosen knowingly, and the reasons were not written down at the
time. Recovery depends on one person (below), which any change here has to
allow for. It is the first thing to revisit if an administrator account is ever
compromised.

**There is no self-service recovery.** A person who loses their authenticator
app and their backup codes cannot get back in by email alone. The host offers
no recovery route, and adding one would put email, the factor two factor
authentication exists to guard, back in charge of the account. The cost is
that some people will lose access and we will say so plainly in the help copy
(`/help/account_management`).

**A reset is done by hand, by one person.** Ben removes two factor
authentication from the Rails console after an identity check: the request must
come from the account's registered email address, and the person must give the
month and year they signed up, matched to `created_at` within a month. The
second check tests recall, not proof, and it is deliberately modest. The
steps are in `doc/two-factor-reset-runbook.md`. The host has no admin reset
action (its admin two factor page only shows enrolment counts), so the
alternative was a patch to the host's admin area, which is more for a small team
to maintain than a runbook. Only Ben does resets, through the existing support
inbox.

What that commits us to:

- **A reset removes the second factor and nothing else.** The account's
  password and email are untouched, and the person signs in with a password
  alone until they enrol again.
- **The reset is the weak point of the whole feature.** If it is easy to talk
  our way through, two factor authentication protects nothing. The runbook says
  to refuse when in doubt.
- **A reset is only as strong as the person's mailbox.** Someone with the
  password and the registered mailbox can pass both checks, because the sign-up
  month and year can be read from an old email in it. We accept that: the checks
  stop a stranger, not a compromised mailbox. After a reset that followed a
  suspected compromise, the runbook asks the person to change their password.
- **If Ben is away, resets wait.** We accept that over sharing console access
  more widely.
- **The encrypted secret depends on the key pair** described in
  [ADR 0007](0007-alaveteli-0-47-0-0-is-a-one-way-upgrade.md). Losing the key
  makes every enrolled secret unreadable and sends everyone who enrolled through
  a reset.

_Decided 2026-12-16 (triage of #1198)._
