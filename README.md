# Ontario Hunt Finder

Hunting times, an offline map, spots and season dates for Ontario, as a web app for iPhone.

The app is in `web/` and needs no build step. `wrangler.toml` publishes it to Cloudflare as its own site, `ontario-hunt-finder`, separate from Dish Sky Finder on `claude/web-app`.

Season dates cover up to March 31, 2027 and live in `SEA` in `web/index.html`.
