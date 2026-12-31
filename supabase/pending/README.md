# Database scripts waiting to be run

Copied, unchanged, from the SQL blocks inside `dv-nation-community.html`.
On 31 Dec 2026 the app calls about 150 database functions and only 7 exist in the
Supabase project, so most of these have not been applied there.

**Do not paste and run these blindly.** Some (`02`, `extra-growth`, `extra-owner-access`,
`extra-money`) create or drop policies and could undo the security fixes applied on
26 and 29 December. `extra-feed-bucket` may already be applied (the bucket exists).

For each file: back up, review against the live schema, apply one at a time, test.
Order: 01 to 05, 07 to 11, 12 (payments), 13 (admin), 14 (legal), then the extras
that are still needed.

- `01-module1-profiles.sql` (112 lines)
- `02-module2-directory.sql` (235 lines)
- `03-module3-requirements.sql` (1293 lines)
- `04-module4-chat.sql` (960 lines)
- `05-module5-verification.sql` (1277 lines)
- `07-module7-chapters-referrals.sql` (1450 lines)
- `08-module8-events.sql` (1382 lines)
- `09-module9-learn.sql` (211 lines)
- `10-module10-partners.sql` (434 lines)
- `11-module11-notifications.sql` (1411 lines)
- `12-module6-plans-payments.sql` (787 lines)
- `13-module12-admin.sql` (1676 lines)
- `14-module13-legal.sql` (185 lines)
- `extra-growth.sql` (77 lines)
- `extra-affiliate.sql` (37 lines)
- `extra-money.sql` (118 lines)
- `extra-owner-access.sql` (56 lines)
- `extra-feed-bucket.sql` (33 lines)
