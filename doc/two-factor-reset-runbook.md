# Two factor authentication reset runbook

Use this when someone has lost both their authenticator app and their backup
codes and asks us to turn two factor authentication off. Only Ben does resets,
through the support inbox. The reasons are in
[ADR 0010](adr/0010-two-factor-recovery-is-a-manual-reset.md).

A reset removes the second factor and nothing else. It does not touch the
password or the email address. It is the weak point of the whole feature, so
**refuse when in doubt**. A person who can't pass the checks can be told to
sign up again with a new address, and we can't help them regain the old account.

## 1. Check the request

Both must be true. If either isn't, do not reset.

1. **It comes from the account's registered email address.** Open the account
   in the admin area and compare the address with the sender of the message.
   A message from any other address fails, even if it names the right account,
   and even if it says the old address is gone. Replying to a different address
   is not a check.
2. **They give the month and year they signed up, within a month of
   `created_at`.** Ask for it in a reply, don't offer it. Check it against
   `created_at` in the admin area or the console. This tests recall, not proof,
   so it is a floor and not a reason to skip step 1.

A reset is only as strong as the mailbox (see the ADR), so be wary of a request
that is pushed as urgent. Anyone who also asks us to change the email address, the password or the name on
the account at the same time fails this check. Handle that as a separate request.

## 2. Reset from the console

The infrastructure repository's `docs/righttoknow.md` has a "Two factor
authentication" section for this. Practise on a fictional account on staging or
local Docker first (`make console` locally).

```ruby
user = User.find_by!(email: 'person@example.com')   # the registered address
user.created_at                                     # confirm the checked month and year
user.totp?                                          # true if an authenticator is set up
user.disable_otp
user.save                                           # must print true
user.reload.otp_enabled?                            # now false
user.otp_backup_codes                               # now []
```

`disable_otp` is the same call the "turn off" button makes for a signed in
person, so a reset leaves the account exactly as if they had done it
themselves. The stored secret stays on the row, unused, until they enrol again
and it is replaced.

If `save` prints `false`, run `user.errors.full_messages` and stop. An
unrelated validation on an old account can block it. Don't skip validations
untested: open an issue with the error and tell the person it will take longer.

## 3. Tell the person

Reply from the support inbox. Say that we have turned two factor authentication
off, that they sign in with their password alone, and that they can set it up
again from their profile (`/help/account_management`). Remind them to save
their new backup codes. If they asked because they think someone else got into
the account, also ask them to change their password: a reset does not end
sessions that are already signed in. Don't include the account's details in the reply.

If you refused, say that we can't verify the account and so can't turn it
off, in plain words and without blame. Point them to
[the help page](https://www.righttoknow.org.au/help/account_management#locked_out).

## 4. Record it

Note in the support conversation that you reset it, and which checks they
passed. Don't paste the person's email address or any account details anywhere
else.

## Rehearsal

Last rehearsed on local Docker, 2026-12-16, on a fictional account: the reset
saved, `otp_enabled?` went false and the 12 backup codes were cleared.

- [ ] Rehearse on staging once the infrastructure change for #1198 is applied
  there, including signing in afterwards.
