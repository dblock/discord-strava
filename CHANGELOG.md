### Changelog

* 2026/12/09: Update strava-ruby-client to 3.3.0, which retries Strava requests that fail with 502, 503, 504, 597 or a connection error ([#160](https://github.com/dblock/discord-strava/pull/160)) - [@dblock](https://github.com/dblock).
* 2026/12/09: Ignore Strava activities that were deleted before they could be fetched instead of reporting a 404 error, and stop looking them up again ([#159](https://github.com/dblock/discord-strava/pull/159)) - [@dblock](https://github.com/dblock).
* 2026/12/09: Stop refreshing a Discord token rejected with `invalid_grant` instead of raising on every refresh ([#158](https://github.com/dblock/discord-strava/pull/158)) - [@dblock](https://github.com/dblock).
* 2026/11/25: Remove Renovate; dependencies are updated in periodic dependency sweeps ([#153](https://github.com/dblock/discord-strava/pull/153)) - [@dblock](https://github.com/dblock).
* 2026/11/20: Update rack to 3.2.9 and httparty to 0.25.0 ([#152](https://github.com/dblock/discord-strava/pull/152)) - [@dblock](https://github.com/dblock).
* 2026/11/20: Upgrade Ruby to 4.0.10 and update dependencies to their latest minor versions, leaving Stripe dependencies unchanged ([#150](https://github.com/dblock/discord-strava/pull/150)) - [@dblock](https://github.com/dblock).
* 2026/10/27: Preserve the original Strava error when an API failure has no HTTP response instead of masking it with a nil-response exception during activity delivery ([#137](https://github.com/dblock/discord-strava/pull/137)) - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/10/25: Upgrade rack-server-pages to 0.3; version website assets and nested ribbon artwork with revalidating template caching while preserving installation, OAuth, payments, and API behavior - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/10/24: Redesign all website pages with shared navigation, fixed black ribbon artwork derived from the logo, transparent branding, crisp install buttons, and expandable help while preserving OAuth and payment flows - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/10/23: Upgrade Ruby to 4.0.9 and refresh dependencies, leaving Stripe dependencies unchanged - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/09/16: Add SimpleCov test coverage reporting and a coverage badge to the README - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/08/29: Improved SEO for public marketing pages: canonical URLs, Open Graph/Twitter Card tags, JSON-LD structured data, unique meta descriptions, image `alt` text, `noindex` on transactional pages, and a `sitemap.xml` referenced from `robots.txt` - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/06/23: Disabled Renovate ruby-version manager — Ruby upgrades require manual `bundle install` to keep `Gemfile.lock` in sync - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/06/23: Fixed `connect!` failing to persist athlete with Mongoid 9.1.0, which changed autosave behavior for unchanged embedded subtrees (MONGOID-5751) - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/06/23: Added Renovate `postUpgradeTasks` to run `bundle install` after Ruby version updates, keeping `Gemfile.lock` in sync - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/06/23: Added `.ruby-version` as single source of truth for Ruby version, updated CI workflows and Gemfile to read from it so Renovate updates everything - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/05/03: Throttle past due subscription notifications to at most once every 72 hours - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/05/03: Fixed repeated 404 errors from Strava when trying to rebrag an activity that was deleted and already unbragged - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/05/02: Allow teams with an expired subscription to re-subscribe - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/05/02: Fixed `Team#subscription_info` failing with `NoMethodError: undefined method 'sources'` on `Stripe::Customer` in stripe 13.5.1 by using `Stripe::Customer.list_sources` - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/26: Fixed `inform_system!` and `inform_guild_owner!` re-raising Discord errors (e.g. Missing Access) during subscription expiry notifications, causing spurious NewRelic error reports - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/26: Fixed `brag!` re-raising Discord access errors (Missing Access, Missing Permissions, Unknown Channel) after disabling user sync, causing spurious NewRelic error reports - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/20: Fixed Discord access errors (Missing Access, Missing Permissions, Unknown Channel) not disabling user sync, and Unknown Message errors in rebrag not clearing the stored channel message - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/19: Extended `stats` command to accept date expressions (`weekly`, `monthly`, `yearly`, `quarterly`, `since`, `between`, etc.) - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/19: Format dates without time in stats and leaderboard messages when the time component is midnight; use team timezone when parsing date expressions - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/19: Automatically display pace for run/walk/swim/hike activities and speed for ride/bike activities when using default fields - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/12: Added `set temperature f|c|both` to control temperature units independently from distance units - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/12: Return a 1x1 transparent pixel instead of a 404/403 error when activity maps are not found or have expired - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/11: Port per-channel settings from slack-strava — add `Channel` model, `set activities` command to filter activity types per channel, and per-channel maps/units/fields/userlimit - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/11: Upgrade to Ruby 4.0.2 - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/04/07: Fixed `Stripe::StripeObject#method_missing` error by replacing `customer.subscriptions` with `Stripe::Subscription.list` - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/20: Added `set timezone auto` to detect a team timezone from activity data - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/20: Upgrade to Ruby 4.0.1 - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Upgrade to Ruby 3.4.9 - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Delete activities that become private after being posted - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Refresh Strava athlete profile during activity syncs so renamed athletes show up on new posts immediately - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Automatically disconnect users from Strava when Discord reports they have left the server - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Added `set timezone` - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Added `set userlimit` and `set channellimit` to limit max activities posted per user/channel per day, plus the supporting MongoDB indexes - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2026/03/19: Group virtual and non-virtual activities in leaderboards - [@dblock](https://github.com/dblock), [@Copilot](https://github.com/apps/copilot-swe-agent).
* 2025/10/02: Upgrade to Ruby 3.4.6 - [@dblock](https://github.com/dblock).
* 2025/07/13: Fix: missing calories in activities - [@dblock](https://github.com/dblock).
* 2025/05/25: Assign medals based on rank within an activity type - [@JonEHolland](https://github.com/JonEHolland), [@dblock](https://github.com/dblock).
* 2025/03/30: Added `set retention` - [@dblock](https://github.com/dblock).
* 2025/03/30: Added leaderboard ranges - [@dblock](https://github.com/dblock).
* 2025/02/12: Users that installed the bot are now guild owners - [@dblock](https://github.com/dblock).
* 2025/01/17: Guild owners can disconnect users - [@dblock](https://github.com/dblock).
* 2024/11/30: Display primary activity photo - [@dblock](https://github.com/dblock).
* 2024/11/17: Added `/strada leaderboard` and display medals - [@dblock](https://github.com/dblock).
* 2024/10/09: Fixed [#27](https://github.com/dblock/discord-strava/issues/27), incorrect local time - [@dblock](https://github.com/dblock).
* 2024/07/28: Fixed syncing activities that are created out of order - [@dblock](https://github.com/dblock).
* 2024/07/21: Added `resubscribe` - [@dblock](https://github.com/dblock).
* 2024/07/14: Fixed error handling during updates for multiple identical users across teams - [@dblock](https://github.com/dblock).
* 2024/07/13: Fixed duplicate activities from concurrent updates - [@dblock](https://github.com/dblock).
* 2024/01/02: Add Title, Description, Url, User, Athlete and Date field options - [@dblock](https://github.com/dblock).
* 2023/08/08: Fixed empty maps - [@dblock](https://github.com/dblock).
* 2023/08/07: Display all information on past due subscriptions - [@dblock](https://github.com/dblock).
* 2023/08/07: Fixed undefined `backtrace` in Strava error handling - [@dblock](https://github.com/dblock).
* 2023/07/30: Initial public release - [@dblock](https://github.com/dblock).
