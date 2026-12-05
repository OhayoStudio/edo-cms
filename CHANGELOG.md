# Changelog

Notable changes to EDO CMS. Brand forks track this file to know what's worth cherry-picking.

This project doesn't use tagged releases — `main` is the canonical state. Entries are reverse-chronological and grouped loosely by surface.

## 2026-12 — unknown locales, listing order

- **Unknown `?locale=`** (say `?locale=fr`) counts as none: the page keeps the reader's language from the cookie or the browser, the cookie isn't overwritten with the default, and a story URL with it gets a temporary redirect, not a cached permanent one. One helper, `ApplicationController#url_locale`, now decides this for the locale switch, story redirects and tag redirects.
- **Listings in a stable order**: the articles index, category and tag listings share `Article.newest_first` (`published_at`, then `id`). Category and tag listings had no order at all, and the index had no tie-break, so which articles fell on a page was up to the database and an article could show on two pages.

## 2026-12 — story and tag fixes, stronger tests

- **Story URLs**: `/stories/:slug` uses the same test as `Article.published`, so an article marked published without a publication date answers 404 instead of a permanent redirect to a 404. Slugs aren't unique across stories: the newest public story wins over an older orphan with the same slug.
- **Tag redirects**: an old tag URL with an unknown `?locale=` or a nested `?page[]` redirects instead of raising a 500.
- **Tag names** are unique whatever their case, like the keyword lookup ("Hiking" and "hiking" are one tag). Taking another tag's slug shows one "has already been taken", not two. Before upgrading, check for existing case duplicates (`Tag.group("LOWER(name)").having("COUNT(*) > 1").count`): such a tag can't be saved until one of the pair is renamed or merged.
- **Tests**: the strings test renders the homepage hero and feature card, reads labels in attributes (placeholders, buttons, aria-labels) and full month names; a Japanese-only tagline stays off English pages; the tag lookup is tested through current and former slugs; the stories redirect follows Accept-Language; deleting a video deletes its story.

## 2026-12 — the admin follows the theme colors

- **Admin theme**: the admin layout injects the `--cms-*` variables from Settings → Theme colors (`cms_theme_style_tag`), as the public layout and the article preview do. Before, the admin kept the stylesheet's built-in palette. What follows the settings is everything `theme.css` maps from them under `.brand-theme`: `--color-primary` and friends, the editor's colors, and the gray and slate scales the admin's `text-gray-*` / `border-gray-*` utilities read. The Tailwind brand tokens (`bg-sage-deep`, `bg-cream`, …) stay fixed values, as on the public pages.
- **Safe theme colors**: a color is checked against a safe format on save (`Setting::COLOR_FORMAT`: hex, `rgb()`/`hsl()`, named colors), and a stored value that doesn't fit falls back to the default, so nothing can break out of the `<style>` tag.
- **Turbo**: the theme `<style>` is tracked (`data-turbo-track="reload"`), so saving new colors reloads the page instead of leaving the old ones in the head.

## 2026-12 — two-factor sign-in: races closed

- **One session per login**: a login gets a session only if it closes its own challenge (`consume_otp_challenge!`), under the user row lock that password reset and `users:disable_two_factor` also take, so neither a second request carrying another valid code nor one still checking while a password reset closed the challenge can open one.
- **Off means off**: code checks, attempt claims and recovery-code use require two-factor on in the query itself.
- **Turning it on twice**: the recovery codes are hashed first, then two-factor is turned on under a row lock in one transaction with the new session, so two submits can't overwrite each other (the losing one drops the now-live secret from its cookie). New recovery codes are written only while two-factor is on. A blank secret is refused, and a setup page opened in another session gets a clear message.
- **Logs**: the code is filtered by exact name (`/\Acode\z/`), so params like `region_code` stay readable.

## 2026-12 — optional two-factor sign-in

Needs `db:migrate` (two-factor columns on `users`, `sessions.two_factor_verified_at`) and `bundle install` (`rotp`, `rqrcode`). Nothing changes for an admin who doesn't turn it on.

- **Per admin, opt-in**: Admin → Two-factor shows a QR code for an authenticator app; confirming with a code and the password turns it on and shows 10 one-time recovery codes once (with a text-file download). From then on, sign-in asks for a code (or a recovery code) after the password.
- **Hard to bypass**: the secret being set up stays in the browser's encrypted Rails session until it's confirmed, so a stolen session can't plant one on the account. The second step's state lives on the server (a digest of the browser's token, 5 minutes, 5 wrong codes), so an old cookie can't replay or reset it; each try takes one of the 5 attempts atomically before the code is checked, so parallel requests get no extra tries; each code works once; the step is rate-limited per IP and per account. Codes are filtered from the logs. Making new recovery codes or turning it off needs the password and a code. Turning it on signs out the account's other sessions, and `Session#usable?` refuses any session made without the second factor, for the admin, direct uploads and Action Cable alike. A password reset leaves two-factor on.
- **Encryption keys**: the TOTP secret is encrypted with Active Record encryption. Run `bin/rails db:encryption:init` and add the keys to the credentials before deploying; until then the setup page says so instead of failing. Development and test use throwaway keys.
- **Locked out** (no phone, no recovery codes): `bin/rails users:disable_two_factor EMAIL=someone@example.com` turns it off and signs the account out.

## 2026-12 — public site in the reader's language

- **Japanese pages read in Japanese**: the homepage, About, Colophon, article list and pages, related articles and videos had their labels hard-coded in English ("The archive", "Search articles", "Recently published", counts, the newsletter box, the feed callout…). They now come from `config/locales/views/site.{en,ja}.yml`; page titles reuse the nav labels (`nav.primary.*`), so they match the menu and follow its overrides. English copy is unchanged.
- **Page titles**: `/videos`, `/tags` and `/categories` set their `<title>` from the nav labels with `set_meta_tags`; their `content_for :title` was never read by the public layout, so they had no page title at all.
- **Dates follow the locale**: `strftime` in the public views is replaced by `l(date, format: …)` (new `eyebrow`, `long_day` and `month_year` formats), so `/ja` shows 2026年4月1日 instead of Apr 1, 2026.
- **Tagline and site description per language**: `site.tagline` and `site.meta_description` are editable per language in Settings → Translations. For each language the order is: that Translations entry, then the Tagline / Meta description fields in Settings (every language), then `config/locales` (blank in the template), then the site name (description only). Use the new `site_tagline` helper instead of `cms_setting.tagline`.
- **Video thumbnails**: a video saved with "use the YouTube thumbnail" has no image when that download failed, and the homepage and `/videos` crashed on it. `Video#thumbnail_url` now falls back to YouTube's own thumbnail.

## 2026-12 — tag slugs

Needs `db:migrate` (creates `friendly_id_slugs` and records every current tag slug).

- **Admin can set a tag's slug**: the tag form has a slug field. A typed slug is normalized; a blank one is still made from the name.
- **No more unusable slugs**: a name that gives no slug (Japanese transliterates to nothing, or to its digits alone, e.g. "旅の記録 1ヶ月" → "1") is refused with a message asking for a slug, instead of getting a digits-only slug that reads as a record id. A slug must contain a letter.
- **Stable URLs**: a tag keeps its slug when renamed. Tags use FriendlyId's slug history, so after a slug is corrected the old URL (and a numeric id) answers with a 301 to the current one, keeping `?page`. A former slug stays reserved for its tag.
- **Keyword tags**: an article keyword spelled differently from an existing tag with the same slug ("Travel Notes" vs "travel notes") reuses that tag. A keyword that gives no slug still creates no tag; create the tag in the admin with a slug and the keyword then finds it by name (the field's hint says so).

## 2026-12 — article language

Needs `db:migrate` (`articles.language`, default `"en"`). After migrating, set the language of any non-English article in the admin.

- **Articles have a language**: `en`, `ja`, or `ja_en` (a Japanese body followed by an English version), chosen in the admin form (`Article::LANGUAGES`).
- **Canonical and metadata**: every locale serves the same body, so an article's canonical URL is the page in its own (primary) language. JSON-LD `inLanguage` and `og:locale` follow the article instead of a hard-coded `"en"`, and article pages drop the per-locale hreflang alternates. The sitemap lists each article once, under its canonical URL.
- **Listings follow the reader**: `Article.readable_in(locale)` and `Story.readable_in(locale)` keep the articles written in the reader's language plus bilingual ones. Used by the articles index and search, category and tag pages, the homepage stories (including the latest per category), the RSS feed (whose `<language>` now matches), related articles, About and the category counts. An article still opens from either locale.
- **Tag and category pages**: listed in the sitemap only in the locales where they have readable articles (tags: where they group several), with hreflang alternates only for locales where they list something.
- **Article page**: an article opened in another locale than its own language marks its title and body with `lang` (screen readers, line breaking).
- **Feed links**: About and the colophon link to the locale's feed (`feed_path`) instead of `/feed`.
- **Admin**: the article list and the Pinterest pins link to an article's canonical (own-language) URL.

## 2026-12 — faster first load

- **Editor off public pages**: the Lexxy editor (`lexxy.js` + Active Storage JS, ~335 KB gzipped) was modulepreloaded on every page. It now loads through a new `admin` entry point (`app/javascript/admin.js`, `javascript_importmap_tags "admin"` in the admin layout); public pages render the saved HTML without it.
- **Article styles**: public pages link `lexxy-variables.css` + `lexxy-content.css` instead of `lexxy.css`, which also pulled in the editor's styles through an `@import`. Both layouts track their Lexxy styles (`data-turbo-track: reload`), so moving between the site and the admin reloads the page and the editor boots normally.
- **Sign-in / sign-out**: the login form and the logout button skip Turbo; they cross between layouts, where Turbo would load the destination twice and drop its flash.
- **Web fonts**: the render-blocking Google Fonts stylesheet no longer includes Noto Sans JP (it took the stylesheet from under 1 KB to 152 KB gzipped, and nothing uses `font-jp`) or weight 300 (unused). If your fork uses `font-jp`, see the comment in `layouts/_assets.html.erb` for loading it without blocking.
- **Header logos**: `cms_logo_tag` serves a 192 px-tall WebP variant of a raster logo instead of the original upload (both the light and dark logos are downloaded); SVGs are served as uploaded.
- **Dev port**: `CLAUDE.md` and `bin/dev` say 3107; `Procfile.dev` honours `PORT` (default 3107).

## 2026-12 — author page privacy, password reset, deploy config

- **Privacy**: the public author page (`/authors/:id` and `.json`) showed the author's email, status, role and `deleted_at`. They are removed; a deleted author answers 404. The JSON no longer crashes for an author without an avatar.
- **Fix**: `config/deploy.yml` rendered an unset `MAILER_FROM` as nil, which Kamal rejects ("should be a string"); it is now always a quoted string.
- **Password reset**: the new password and its confirmation must both be plain strings. A password sent as a hash used to report success without changing anything, and a missing confirmation skipped the match check. Reset links use `APPLICATION_HOST` over https instead of `example.com`.
- **Login and password pages**: the login page shows notices ("Password has been reset."); errors are announced (`role="alert"`).

## 2026-12 — settings cache, story URLs, articles title, Sentry

- **Fix**: `Setting.instance` is cached under a key that includes a fingerprint of the `settings` columns. The production cache survives deploys, so after a migration added a Setting column the old cached record raised `MissingAttributeError` until the cache was cleared by hand.
- **Fix**: `/stories/:id` answered 404 for every story (its links use the slug, the controller looked up the id), and the HTML page behind it was leftover scaffold that crashed. Stories are found by slug; the HTML page redirects to the story's article or video (301 when the URL names its locale, 302 otherwise); JSON is unchanged. A story whose article was deleted or taken off the site answers 404, and deleting an article or video now deletes its story (`dependent: :destroy`). `stories/show.html.erb` and `stories/_story.html.erb` are removed.
- **Articles index**: titled with the Articles nav label (`nav.primary.articles`, editable in Settings → Translations) instead of a hard-coded "Stories".
- **Sentry**: errors that code reports and carries on from (`Rails.error.report`, e.g. in jobs) reach Sentry too (`config.rails.register_error_subscriber`).

## 2026-12 — admin login and upload hardening

Needs `db:migrate` (`sessions.last_active_at`). Two-factor authentication is not part of this change.

- **Security**: Active Storage's direct-upload endpoint was open to anyone (a visitor could store a file and link to it under the site's domain). It now needs a signed-in session (`config/initializers/active_storage_admin_only.rb`); without one it answers 401.
- **Security**: `/stories/:id` showed unpublished stories to anyone; it now serves published ones only.
- **Sessions**: they expire after a day idle and a week at most (`Session::IDLE_TIMEOUT`, `ABSOLUTE_TIMEOUT`); before, they never did. Existing sessions older than a week end at the first request after deploy; younger ones start a fresh idle window. The session cookie now expires with the session instead of being permanent. The websocket follows the same rule.
- **Login**: the Rails session is renewed at login (session fixation) and cleared at logout; a per-account rate limit joins the per-IP one; a login lands on the admin (or the admin page that asked for it) instead of the homepage.
- **Password reset**: a blank or short (< 12 characters) password is refused (it used to report success and keep the old one); a reset signs out every session; reset requests are limited to 5 an hour.
- **Mail**: the sender is `MAILER_FROM`, else the contact email from Settings, instead of `from@example.com`.

## 2026-11 — article reading time

- **Fix**: creating an article with the "Reading time" field empty failed with "Reading time is not a number", though the field says it is calculated on save. `Article#calculate_reading_time` now runs `before_validation` instead of `before_save`.

## 2026-11 — admin error handling, not found page, story video

- **Fix**: a failed admin save with a new upload (article, video, author, settings) crashed with "Cannot get a signed_id for a new record" instead of showing the errors. New helper `stored_attachment?`.
- **Admin**: the file picked before a failed save is kept and sent back by reference (`Admin::BaseController#keep_uploads`, `admin/shared/_kept_upload`), so it doesn't have to be picked again.
- **Admin**: the article form requires a title (5–200 characters) and a body before it is sent (Lexxy's `required`).
- **Not found page**: every 404 renders `ErrorsController#not_found` in the site layout and the visitor's language, with status 404 and `noindex`. A missing or unpublished record no longer redirects to the home page. `config.exceptions_app` in `config/application.rb`.
- **Story video**: one encode at a time (file lock, `Busy` → flash), `nice -n 10`, killed after 100 s; `proxy.response_timeout: 120` in `config/deploy.yml`.
- **Article page**: the hero image uses `object-contain`, so it is shown whole instead of cropped.
- **Brakeman** 8.1.1 (CI runs it with `--ensure-latest`).

## Unreleased

_Polish for going public:_ added `CONTRIBUTING.md`, `SECURITY.md`, this changelog, and a "Why is this public?" header in the README. No code changes.

## 2026-05 — local-dev + propshaft fixes

- **Fix**: `cms_favicon_url` / `cms_logo_or_favicon_url` were calling `rails_representation_url` on raw ActiveStorage attachments, which silently returned nil and crashed Propshaft. Switched to `url_for`; dropped `favicon_link_tag` in layouts (it routes through Propshaft regardless of input). [`a17ad0e`, `ad8e878`]
- **Dev port**: `bin/dev` now binds to `3107` (was `3005`, which was getting claimed by other local servers).
- **Lexxy**: pinned to `~> 0.9.3.beta` (0.9.12 introduced an incompatibility upstream).
- **Rubocop**: layout cleanup in `MetaTagsHelper`.

## 2026-05 — Setting-driven branding + design integration

- **Favicon, logos, OG image** now sourced from `Setting` attachments first, with `public/` fallbacks for fresh installs. Layout, admin layout, PWA manifest, and `schema.org` JSON-LD all read from Setting. [`669c3e1`]
- **Replaced EdoCms placeholder assets** with a generic edo-cms-branded mark so the template doesn't ship someone else's brand.
- **Typography editor**: new `Setting#fonts` JSONB column + `FONT_DEFAULTS` covering 5 roles (display, serif, jp, jp_serif, mono). Layout's Google Fonts `<link>` is built dynamically — pick a font in admin, no deploy needed.
- **Tailwind `@theme` rewired** through `--cms-*` runtime vars so every utility (`bg-cream`, `text-sage-deep`, `font-display`) re-themes when Settings change.
- **Surplus design tokens** (sky-soft, sun-deep, ink-muted, etc.) live in `app/assets/stylesheets/theme_extras.css` and load alongside the main theme stylesheet.

## 2026-05 — Brand-leakage cleanup

- **Genericized** `bin/deploy-{production,staging}` — replaced hardcoded EdoCms URLs / `ghcr.io/ohayostudio/edo` image tags / production IPs with env-driven placeholders (`REGISTRY_IMAGE`, `DEPLOY_HOST`, `APPLICATION_HOST`). [`5e2c15d`]
- **`.github/ISSUE_TEMPLATE/article.yml`** — dropped brand-specific wording, hardcoded category list, Japan-related field, and auto-assignment. Now a general-purpose article-tracking template.
- **`.gitignore`** — removed vestigial `edo-cms*.json` patterns.
- **Deleted** `script/{prepare_articles,search_sources,flickr_auth}.rb` — personal article-prep / OAuth tools with hardcoded paths or unused dependencies.

## 2026-05 — Optional demo content

- **`db/seeds/demo.rb`** — plants an Author, a Category, 5 articles with solid-color placeholder images, and 5 videos with real YouTube thumbnails (fair-use linking; replace with your own content). Gated by `SEED_DEMO_CONTENT=1` so production stays minimal. [`dc33c01`]

## 2026-05 — Infrastructure tuning

- **Dependabot**: weekly schedule, patch+minor grouped per ecosystem, Docker ecosystem added. [`9583bb3`]
- **`Author#status` defaults to `:active`** via `after_initialize` — mirrors the `Article` pattern, prevents `humanize` crashes when callers don't set the status explicitly. [`76c0f43`]

## 2026-05 — Footer + dark mode

- **Footer nav** now supports `terms` + `privacy` keys via the nav registry (EN + JA labels). [`59b2200`]
- **Dark-mode variants** for the "Latest stories" footer on `/about`.
- **Dark-mode flash** fixed — inline script before stylesheets sets the right class on `<html>` so first paint matches the user's saved preference. [`20875f4`]

## 2026-05 — Umami analytics

- **Self-hosted Umami** as a Kamal accessory (Umami app + dedicated Postgres, routed via Kamal proxy on a subdomain). [`c93d1c7`]
- **Local docker-compose** stack at `docker-compose.umami.yml` for dev testing.
- **Admin toggle** at `/admin/settings → Analytics` — enable Umami + paste Website ID + host.
- **Custom events** via native `data-umami-event` on story cards (`story_click`) and the newsletter submit button (`newsletter_signup`). No JS required.

## 2026-04 — CMS-editable i18n

- **`Setting::EDITABLE_TRANSLATION_KEYS`** whitelist — admin can override specific i18n strings per locale at `/admin/settings → Translations` without touching YAMLs or redeploying. Anything outside the whitelist is silently dropped. [`5eeeaaf`]
- **Curated nav registry** — admin picks **keys** (one per line) into Primary/Footer nav textareas; the renderer maps each to a translated label and locale-aware path. Replaces the old free-text URL pairs. [`e3c16c1`]
- **Default palette** swapped from brand brown to the calm-morning sage / ink palette. [`d7c03d1`]
- **`LocalizedContent` concern** + bilingual About / Colophon — per-locale rich text columns. [`90d2ab9`]

## 2026-04 — Static markdown pages

- **`PagesController`** — serves bilingual markdown from `db/seeds/pages/<slug>.<locale>.md`. Slug whitelist gate in the controller; routes added per page. Ships with `terms` + `privacy` starters; extend by appending to the whitelist + dropping new `.md` files into the seed directory. [`4c1307c`]

## Earlier

The pre-2026-04 history is the original brand-coupled lineage — kept for archaeological purposes but not summarized here. Anything you want from before the [`4c1307c`] split point should be cherry-picked deliberately, not by date.
