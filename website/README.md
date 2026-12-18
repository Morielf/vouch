# Vouch website

Static marketing site for Vouch (used for the Amazon Associates application and as the app's public page).
Hosted free on Vercel (project `vouch-app`, root directory `website`, build `python3 build.py`, output `dist`).

## Change the Amazon tag or contact email
Edit `config.json`:
- `amazon_tag`: your Associates tracking ID from amazon.it (looks like `yourname-21`). Every Amazon link gets `&tag=...`.
- `contact_email`: shown on the Contact page.

Then commit and push; Vercel rebuilds. To preview locally: `python3 build.py` and open `dist/index.html` through any static server.

## Pages
Home, Picks (3 buying guides), About, Contact, Privacy policy, Affiliate disclosure (EN + IT Amazon wording). App screenshots are from the B v4 design prototype, with sample data.
