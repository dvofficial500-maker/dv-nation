# DV Nation Community — finish the backend

Hand this whole file to the agent. Do the work. Do not invent a second database.

## Project lock

- Supabase project: **DV NATION COMMUNITY**
- Project ref: `mwhkizwooqhrnrnqtjfn`
- Region: Mumbai
- GitHub: `dvofficial500-maker/dv-nation` branch `main`
- Live pages:
  - https://dvofficial500-maker.github.io/dv-nation/dv-nation-community.html
  - https://dvofficial500-maker.github.io/dv-nation/dv-nation-app.html
  - https://dvofficial500-maker.github.io/dv-nation/dv-nation-central-command.html
- **Never open, query, or migrate the DVCONSTRUCTION Supabase project.**

## Already done in this repo

File: `sql/2026-12-31-community-completion.sql`

It is additive. No `DROP TABLE`, no `TRUNCATE`, no delete of old rows. It adds:

- Storage buckets `feed-media` (public read, owner folder upload), `verification-docs`, `chat-files` (private, owner only)
- `profile_cards`, `get_profile_social` (name and avatar only)
- Notification settings: `notification_my_state`, `notification_save_preferences`, `notification_mark_read`, `notification_catalog`
- Requirements: `post_requirement`, `get_my_requirements`, `get_open_opportunities`, `get_my_lead_matches`
- Chat: `open_member_chat`, `get_my_inbox`, `get_conversation`, `get_messages`, `send_chat_message`, `mark_conversation_read`
- Events: `event_list`, `event_detail`, `event_host_create`, `event_rsvp`, `my_events`
- Trust: `submit_verification_application`, `get_my_trust_status`, `submit_member_review`, `get_business_reviews`

New tables are prefixed `dvn_` and have RLS with **no** direct anon/authenticated grants. Only the functions above can read or write them.

## Run this once (human, about 2 minutes)

1. Open https://supabase.com/dashboard and select **DV NATION COMMUNITY** (`mwhkizwooqhrnrnqtjfn`). Confirm the ref in the URL. If it is not that ref, stop.
2. SQL Editor → New query.
3. Paste the full file `sql/2026-12-31-community-completion.sql`.
4. Run. Fix nothing by deleting old tables. If a statement errors, stop and report the exact error.
5. Storage → confirm buckets `feed-media`, `verification-docs`, `chat-files`.
6. On the community site, log in with email and check:
   - Feed still loads (`get_feed` already existed; do not replace it).
   - Profile shows Posts / Followers / Following.
   - A text post works. A photo upload works only after the bucket exists.
   - Notifications page no longer says Module 11 SQL is pending. Saving settings sticks.
   - Posting a requirement (title ≥ 10, description ≥ 30, real 10-digit phone, consent ticked) appears under My Requirements. The phone must not appear on the public Open list.
   - Two members can open chat and send a message.
   - Host an event, RSVP, see it on My events. Meeting link only for host or confirmed RSVP.
   - Document verification submit stores the path, and the file is not publicly readable.

## Hard rules for any further SQL

- Phone and email never appear in a function granted to `anon`, except the owner's own `get_my_requirements` and their own notification settings.
- Do not put the service-role key in HTML, JS, or GitHub.
- Do not `CREATE OR REPLACE` these functions that **already exist**: `get_feed`, `get_my_access`, `get_my_credit_balance`, `get_my_billing`, `get_billing_catalog`, `get_my_advisor_plans`, `admin12_overview`, `admin12_catalogue`, `admin12_queues`, `admin12_chapters_events`, `admin12_learn_partners`, `admin_lead_monitor`, `admin_list_lead_reports`, `lead_module3_status`.
- Max 5 requirement posts per member per Asia/Kolkata day. Duplicate title+city inside 24 hours is rejected.
- Lead phone is shared only after an explicit accept. Do not build `unlock_contact` so it returns a phone to anon.
- Razorpay stays test-mode until the owner says the live account is approved. Activation only after webhook signature check, never from a browser success callback.
- Phone OTP stays off until an SMS provider is connected. Do not fake "verified".
- Do not seed `super_admin` until the owner has signed up and gives that user's uuid.
- Agents do not move money, refund, delete, or change roles without a stored human approval.

## Still missing — build these next, same rules

Checked live on 31 Dec 2026. These RPCs return "function not found". The website already calls them. Read the call site in `dv-nation-community.html` (the JS is base64 in the script tags; decode `app-main.js`) and match the argument names exactly.

Lead routing: `accept_quote`, `send_quote`, `unlock_contact`, `not_interested`, `close_requirement`, `report_fake_lead`, `submit_deal_outcome`, `admin_review_requirement`, `admin_resolve_lead_report`.

Chat admin and enquiries: `send_direct_enquiry`, `respond_enquiry`, `share_contact`, `open_requirement_chat`, `report_chat`, `block_user`, `get_my_enquiry_quota`, `chat_module4_status`, `admin_list_chat_reports`, `admin_resolve_chat_report`.

Trust admin: `admin_list_verification_applications`, `admin_decide_verification`, `admin_list_member_reports`, `admin_decide_member_report`, `admin_sanction_member`, `admin_recompute_all_trust`, `check_phone_banned`, `sync_phone_verification`, `trust_module5_status`, `report_member`.

Billing (structure only, no live capture): `create_billing_order`, `request_billing_refund`, `billing_module6_status`, `admin_list_billing`, `admin_upsert_plan`, `admin_set_billing_config`, `admin_resolve_billing_refund`.

Chapters and referrals: `chapter_list`, `chapter_detail`, `chapter_join`, `chapter_leave`, `chapter_create_request`, `chapter_member_remove`, `chapter_leader_transfer`, `chapter_settings_update`, `my_network`, `network_module7_status`, `referral_give`, `referral_recipients`, `referral_thank_you`, `referral_update_status`, `givers_leaderboard`, `meeting_save`, `attendance_mark`, `waitlist_decide`, `admin_chapter_create`, `admin_chapter_decide`, `admin_member_search`, `admin_network_overview`.

Events admin: `event_rsvp_cancel`, `event_checkin`, `event_feedback_submit`, `event_gallery_add`, `event_gallery_decide`, `event_rsvp_remind`, `event_ticket_order`, `events_module8_status`, `admin_event_save`, `admin_event_decide`, `admin_event_attendees`, `admin_event_remind`, `admin_events_overview`.

Learn and partners: `learn_track_view`, `learn_module9_status`, `partner_list`, `partner_request_callback`, `partner_withdraw_callback`, `partner_module10_status`, `partner_admin_overview`, `partner_admin_save_partner`, `partner_admin_set_callback`.

Notifications admin: `notification_register_push`, `notification_unregister_push`, `notification_admin_overview`, `notification_admin_retry`, `notification_admin_save_event`, `notification_admin_save_provider`, `notification_admin_save_template`, `notification_admin_test`, `notification_build_digests`, `notification_module11_status`.

Control room writes: `admin12_article_save`, `admin12_audit_log`, `admin12_broadcast_preview`, `admin12_broadcast_send`, `admin12_broadcasts`, `admin12_category_save`, `admin12_chapter_event_action`, `admin12_city_save`, `admin12_coupon_save`, `admin12_learn_partner_action`, `admin12_member_status`, `admin12_members`, `admin12_payments`, `admin12_plans_coupons`, `admin12_queue_action`, `admin12_roles_list`, `admin12_set_role`, `admin12_set_setting`, `admin12_settings`.

Advisor: `review_advisor_plan`. Do not claim free-form AI is live. The edge function `advisor-chat` is reachable but was still on the guided-profile script on 31 Dec 2026.

## Not this task

- Razorpay live KYC and real charges
- SMS OTP provider
- Founder super-admin seed
- Native Play Store or App Store apps
- Replacing Central Command's proposed admin tables (`admin_profiles`, `admin_audit_events`). `approval_requests` and `feature_flags` already exist; do not recreate them blindly.
- Any edit on DVCONSTRUCTION
