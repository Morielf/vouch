#!/usr/bin/env python3
"""Builds the static Vouch website into website/dist.

Edit config.json (Amazon tag, contact email), then run:  python3 website/build.py
"""
import json, shutil, urllib.parse
from pathlib import Path

ROOT = Path(__file__).parent
SRC, OUT = ROOT / "src", ROOT / "dist"
CFG = json.loads((ROOT / "config.json").read_text())
TAG = CFG.get("amazon_tag", "").strip()
EMAIL = CFG.get("contact_email", "").strip()
SITE = CFG.get("site_url", "").rstrip("/")
UPDATED = CFG.get("updated", "December 2026")

DISCLOSURE_EN = "As an Amazon Associate I earn from qualifying purchases."
DISCLOSURE_IT = "In qualità di Affiliato Amazon io ricevo un guadagno dai relativi acquisti idonei."

# Drawings reused from the app's design (no product photos are used on this site).
ART = {
  "head": '<path d="M30 62V50a30 30 0 0 1 60 0v12" fill="none" stroke="#1b1e24" stroke-width="6" stroke-linecap="round"/><rect x="22" y="56" width="20" height="32" rx="9" fill="#1b1e24"/><rect x="78" y="56" width="20" height="32" rx="9" fill="#1b1e24"/><rect x="26" y="60" width="8" height="24" rx="4" fill="#3b4150"/>',
  "vac": '<circle cx="60" cy="66" r="36" fill="#2a2d35"/><circle cx="60" cy="66" r="26" fill="#3b4150"/><circle cx="60" cy="52" r="7" fill="#9aa3b5"/><rect x="40" y="96" width="40" height="5" rx="2.5" fill="#1b1e24" opacity=".3"/>',
  "coffee": '<rect x="30" y="18" width="60" height="82" rx="8" fill="#1b1e24"/><rect x="38" y="28" width="44" height="14" rx="3" fill="#3b4150"/><rect x="50" y="50" width="20" height="8" rx="2" fill="#5a6070"/><rect x="48" y="74" width="24" height="18" rx="4" fill="#fff"/>',
}
TINT = {"head": "#DDE5F0", "vac": "#E4E2EC", "coffee": "#EDE3D6"}

def art(k, size):
    return f'<svg width="{size}" height="{size}" viewBox="0 0 120 120" aria-hidden="true">{ART[k]}</svg>'

def amazon(query):
    params = {"k": query}
    if TAG:
        params["tag"] = TAG
    return "https://www.amazon.it/s?" + urllib.parse.urlencode(params)

NAV = [("/", "Home"), ("/picks/", "Picks"), ("/about/", "About"), ("/contact/", "Contact")]

def page(path, title, desc, body, active=""):
    nav = "".join(
        f'<a href="{h}"{" aria-current=page" if h == active else ""}{" class=hide-s" if h == "/about/" else ""}>{t}</a>'
        for h, t in NAV)
    canon = f'<link rel="canonical" href="{SITE}{path}">' if SITE else ""
    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
{canon}
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:image" content="{SITE}/assets/app-home.webp">
<meta name="theme-color" content="#F4EFE7">
<link rel="icon" href="/assets/favicon.png">
<link rel="apple-touch-icon" href="/assets/icon-180.png">
<link rel="preload" href="/assets/bricolage.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="/assets/site.css">
</head>
<body>
<div class="ribbon">Vouch earns from qualifying purchases made through some links on this site. <a href="/disclosure/">How that works</a></div>
<header class="top"><div class="wrap">
<a class="logo" href="/"><img src="/assets/icon-180.png" alt="" width="32" height="32">Vouch</a>
<nav aria-label="Main">{nav}</nav>
</div></header>
<main>
{body}
</main>
<footer><div class="wrap">
<div class="cols">
<div><a class="logo" href="/"><img src="/assets/icon-180.png" alt="" width="32" height="32">Vouch</a>
<p style="margin-top:14px;max-width:38ch">The best real comments about a product, from across the web, in one place. An iPhone app made in Italy.</p></div>
<div><b>Read</b><ul><li><a href="/picks/">Picks</a></li><li><a href="/about/">About</a></li></ul></div>
<div><b>Info</b><ul><li><a href="/contact/">Contact</a></li><li><a href="/privacy/">Privacy policy</a></li><li><a href="/disclosure/">Affiliate disclosure</a></li></ul></div>
</div>
<p class="disc">{DISCLOSURE_EN}<br>{DISCLOSURE_IT}<br>Amazon and the Amazon logo are trademarks of Amazon.com, Inc. or its affiliates. © 2026 Vouch.</p>
</div></footer>
</body>
</html>
"""
    dest = OUT / path.strip("/") / "index.html" if path != "/" else OUT / "index.html"
    if path == "/404":
        dest = OUT / "404.html"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(html)

# ---------------------------------------------------------------- picks content
PICKS = [
  {
    "slug": "noise-cancelling-headphones",
    "art": "head",
    "tag": "Audio",
    "title": "Noise-cancelling headphones: what to check before you buy",
    "short": "Comfort, calls, codecs and the hinge. Four over-ear pairs worth a look, from flagship to budget.",
    "lede": "Spec sheets for over-ear noise-cancelling headphones look almost identical now. The differences that matter show up after weeks of wearing them, and that is exactly where owners' comments are most useful.",
    "guide": """
<h2>What to check first</h2>
<ul>
<li><b>Comfort over hours, not minutes.</b> Clamp force and ear-cup depth decide whether a pair works on a long flight. If you wear glasses, look for comments from people who do too.</li>
<li><b>Calls outdoors.</b> Noise cancelling for you and microphone quality for the person you call are separate things. Wind is the usual weak spot.</li>
<li><b>Your phone's codec.</b> High-resolution codecs such as LDAC only work on Android. On an iPhone, Bluetooth headphones use AAC, so paying extra for LDAC gains you nothing.</li>
<li><b>Hinges and headbands.</b> Durability problems tend to appear after a few months. Keep the receipt and check how the brand handles warranty claims in your country.</li>
<li><b>Touch controls.</b> Some people love swipe gestures, others trigger them by accident. If you prefer buttons, filter for them.</li>
</ul>
""",
    "items": [
      ("Sony WH-1000XM6", "People who want a well-rounded flagship with strong noise cancelling", "Strong all-round noise cancelling, multipoint pairing, a mature companion app.", "One of the pricier options; touch controls are not for everyone.", "Sony WH-1000XM6"),
      ("Bose QuietComfort Ultra Headphones", "Frequent flyers who rank comfort and quiet above everything", "Bose's comfort-first fit and class-leading noise cancelling.", "Premium price; check the latest firmware notes before you buy.", "Bose QuietComfort Ultra Headphones"),
      ("Sennheiser Momentum 4", "Long battery life and a warmer, music-first sound", "Very long rated battery life and a sound tuning many listeners like.", "The carry case is larger than some rivals'.", "Sennheiser Momentum 4 Wireless"),
      ("Soundcore Space One", "A first pair of noise-cancelling headphones on a budget", "Most of the flagship features at a fraction of the price.", "Build and microphone are a step below the big brands.", "Soundcore Space One"),
    ],
  },
  {
    "slug": "robot-vacuum-and-mop",
    "art": "vac",
    "tag": "Home",
    "title": "Robot vacuum and mop combos: the questions owners wish they had asked",
    "short": "Self-emptying docks, mop lifting, pet hair and running costs. Three combos compared.",
    "lede": "A robot that vacuums and mops can save real time, but the long-term experience depends on the dock, the app and the cost of spare parts more than on suction numbers.",
    "guide": """
<h2>What to check first</h2>
<ul>
<li><b>How the mop handles carpet.</b> Look for mops that lift or detach automatically if you have rugs. Otherwise you will be moving rugs by hand.</li>
<li><b>Dock maintenance.</b> Self-emptying and self-washing docks still need you to refill clean water, empty dirty water and change bags. Check how often owners say they do it.</li>
<li><b>Hair tangles.</b> With long hair or pets, rubber or anti-tangle brush designs make a big difference.</li>
<li><b>Obstacle avoidance.</b> Cables, socks and pet accidents are where cheaper navigation struggles.</li>
<li><b>Running costs.</b> Price up dust bags, filters, mop pads and side brushes for a year before you compare robots.</li>
<li><b>Privacy.</b> Camera-based robots send data to an app. Read the maker's privacy settings and turn off what you do not need.</li>
</ul>
""",
    "items": [
      ("Roborock S8 MaxV Ultra", "Large homes where you want the dock to do as much as possible", "A very capable all-in-one dock and strong mopping for a robot.", "Expensive, and the dock takes real floor space.", "Roborock S8 MaxV Ultra"),
      ("eufy X10 Pro Omni", "Most of the high-end features at a lower price", "Self-washing dock and good value for the feature list.", "Check owners' notes on navigation in cluttered rooms.", "eufy X10 Pro Omni"),
      ("iRobot Roomba Combo j9+", "People already in the iRobot app and ecosystem", "Mop pad that lifts onto the top of the robot over carpet.", "Check the latest news on iRobot support and spare parts before buying.", "iRobot Roomba Combo j9+"),
    ],
  },
  {
    "slug": "espresso-at-home-for-beginners",
    "art": "coffee",
    "tag": "Kitchen",
    "title": "Espresso at home for beginners: bean-to-cup, manual or capsule?",
    "short": "Three very different ways to make coffee at home, and who each one suits.",
    "lede": "The best home coffee machine depends less on the machine and more on how much effort you want to put in every morning. Here are three routes, from push-button to hands-on.",
    "guide": """
<h2>Pick the route before the machine</h2>
<ul>
<li><b>Bean-to-cup</b> grinds and brews at the press of a button. Least effort with fresh beans, but you trade some control and need to keep the brew unit clean.</li>
<li><b>Manual espresso with a grinder</b> gives the best results if you enjoy learning. Expect a few weeks of practice and some wasted coffee while you dial in.</li>
<li><b>Capsules</b> are the fastest and cleanest, but the cost per cup is higher and you are tied to one capsule system.</li>
</ul>
<h2>What to check first</h2>
<ul>
<li><b>Cleaning routine.</b> Descaling, milk system cleaning and brew unit rinsing are where owners' happiness is won or lost.</li>
<li><b>Milk drinks.</b> If you mostly drink cappuccino, the milk system matters more than the espresso.</li>
<li><b>Hard water.</b> Many parts of Italy have hard water. Use the machine's filter and descale on schedule.</li>
</ul>
""",
    "items": [
      ("De'Longhi Magnifica Evo", "Push-button espresso from fresh beans with little fuss", "Simple bean-to-cup with an Italian brand behind it and easy service.", "Less control over the shot than a manual machine.", "De'Longhi Magnifica Evo"),
      ("Sage Barista Express", "Beginners who want to learn real espresso", "Built-in grinder and a proper portafilter for hands-on espresso.", "There is a learning curve, and it takes counter space.", "Sage Barista Express"),
      ("Nespresso Vertuo Pop", "Fast coffee with nothing to clean or weigh", "Compact, quick and very easy to use.", "Higher cost per cup and only Vertuo capsules fit.", "Nespresso Vertuo Pop"),
    ],
  },
]

def pick_card(p):
    return f"""<a class="card" href="/picks/{p['slug']}/">
<div class="art" style="background:{TINT[p['art']]}">{art(p['art'],120)}</div>
<div class="body"><span class="tag">{p['tag']}</span><h3>{p['title']}</h3><p>{p['short']}</p></div></a>"""

def pick_page(p):
    items = ""
    for name, who, why, care, query in p["items"]:
        items += f"""<div class="pick"><div class="row">
<div class="ico" style="background:{TINT[p['art']]}">{art(p['art'],60)}</div>
<div><h3>{name}</h3><div class="for">Good for: {who}</div>
<div class="pc"><div class="p"><b>Why consider it</b>{why}</div><div class="n"><b>Think twice if</b>{care}</div></div>
<a class="buy" href="{amazon(query)}" rel="sponsored nofollow noopener" target="_blank">See it on Amazon.it <small>(affiliate link)</small></a>
</div></div></div>"""
    body = f"""<article class="wrap narrow article">
<span class="kicker">{p['tag']} · Vouch pick</span>
<h1 style="font-size:clamp(38px,5.4vw,60px)">{p['title']}</h1>
<p class="meta">By the Vouch team · Updated {UPDATED}</p>
<div class="note"><b>Affiliate links.</b> {DISCLOSURE_EN} {DISCLOSURE_IT} Commissions never change which products we include or what we say about them.</div>
<p class="lede">{p['lede']}</p>
<div class="hero-art" style="background:{TINT[p['art']]}">{art(p['art'],170)}</div>
<div class="prose">
{p['guide']}
<h2>Worth a look</h2>
<p class="muted">Listed in no particular order. We do not show prices because they change daily: check the current price on the store page.</p>
{items}
<h2>Before you buy</h2>
<p>Read the most liked comments from real owners, not only the star rating. In the Vouch app you can see the top comments about each of these products from YouTube, Reddit, Bluesky and more, side by side, ranked by how many people agreed with them.</p>
</div>
</article>"""
    page(f"/picks/{p['slug']}/", f"{p['title']} | Vouch", p["short"], body, "/picks/")

# ---------------------------------------------------------------- pages
def build():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir()
    shutil.copytree(SRC / "assets", OUT / "assets")

    cards = "".join(pick_card(p) for p in PICKS)
    home = f"""<div class="wrap hero">
<div>
<span class="kicker">iPhone app · Coming soon to the App Store</span>
<h1>Every honest review, in one place.</h1>
<p class="lede">Vouch gathers the most liked comments about a product from YouTube, Reddit, Bluesky and more, so you can see what real owners love and what they regret before you buy.</p>
<div class="btns"><a class="btn solid" href="/picks/">Read our picks</a><a class="btn ghost" href="#how">How it works</a></div>
</div>
<div class="phones" aria-hidden="true">
<img class="p1" src="/assets/app-home.webp" alt="" width="290" height="628">
<img class="p2" src="/assets/app-product.webp" alt="" width="290" height="628">
</div>
</div>

<section class="band" id="how"><div class="wrap">
<div class="sec-head"><h2>Search once.<br>Read what matters.</h2><p>Star ratings hide the details. The comments other people agreed with most are where the useful truth is.</p></div>
<div class="steps">
<div class="step"><div class="n">1</div><h3>Search any product</h3><p>Type a name or paste a link. Vouch finds the exact model, with a photo, so you know you are reading about the right thing.</p></div>
<div class="step"><div class="n">2</div><h3>See the top comments</h3><p>The best comment from each platform first, then each platform's top 10, ranked by likes. Platforms are never mixed into one fake score.</p></div>
<div class="step"><div class="n">3</div><h3>Decide and buy</h3><p>A short AI summary with the counts behind it, video reviews, specialist sites, and where to buy in Italy: Amazon.it, MediaWorld, Unieuro and more.</p></div>
</div>
<div class="platforms" aria-label="Sources"><span>YouTube</span><span>Reddit</span><span>Bluesky</span><span>Stack Exchange</span><span>Hacker News</span><span>Specialist review sites</span><span>Vouch reviews</span></div>
</div></section>

<section><div class="wrap">
<div class="sec-head"><h2>A look inside the app</h2><p>Screens from the current Vouch design, shown with sample data while the app is in testing.</p></div>
<div class="shots">
<figure><img src="/assets/app-home.webp" alt="Vouch home screen with a search field, category chips and popular products" width="300" height="650" loading="lazy"><figcaption><b>Home</b>Search by name, keyword or link, or browse what people loved this week.</figcaption></figure>
<figure><img src="/assets/app-product.webp" alt="Vouch product page showing 71 percent of likes on positive comments, what the product is loved for and what to watch out for" width="300" height="650" loading="lazy"><figcaption><b>Product page</b>One honest number: how many of the likes went to positive comments.</figcaption></figure>
<figure><img src="/assets/app-where-to-buy.webp" alt="Where to buy sheet listing Amazon, idealo, MediaWorld and TikTok Shop with a commission notice at the top" width="300" height="650" loading="lazy"><figcaption><b>Where to buy</b>Stores you choose first. Affiliate links are always labelled.</figcaption></figure>
</div>
</div></section>

<section class="band"><div class="wrap">
<div class="sec-head"><h2>Vouch picks</h2><p>Short, practical buying guides written from what owners actually say. <a href="/picks/">All picks</a></p></div>
<div class="cards">{cards}</div>
</div></section>

<section><div class="wrap">
<div class="cta"><div><h2>Coming to iPhone</h2><p>Vouch is in testing now and will be on the App Store soon. Until then, our picks are the best way to see how we think about buying well.</p></div><a class="btn solid" href="/contact/">Get in touch</a></div>
</div></section>"""
    page("/", "Vouch: every honest review, in one place", "Vouch gathers the most liked comments about a product from YouTube, Reddit, Bluesky and more, so you can see what real owners think before you buy.", home, "/")

    picks_body = f"""<div class="wrap article"><span class="kicker">Buying guides</span><h1>Vouch picks</h1>
<p class="lede" style="max-width:52ch">Practical guides to choosing well, built around the questions owners raise most often. We do not accept payment for placement.</p></div>
<section style="padding-top:24px"><div class="wrap"><div class="cards">{cards}</div></div></section>"""
    page("/picks/", "Picks | Vouch", "Practical buying guides from Vouch, built around what real owners say.", picks_body, "/picks/")
    for p in PICKS:
        pick_page(p)

    about = """<article class="wrap narrow article"><span class="kicker">About</span><h1>Why we made Vouch</h1>
<div class="prose">
<p class="lede">Before buying anything expensive, most of us end up with ten tabs open: a YouTube review, a Reddit thread, a forum, the shop's star rating. Vouch puts the most useful parts of all of that on one screen.</p>
<h2>What Vouch does</h2>
<p>Vouch is an iPhone app. You search for a product, and it shows the comments that the most people agreed with on each platform, such as YouTube, Reddit, Bluesky, Stack Exchange and Hacker News, alongside video reviews, specialist review sites and reviews written by Vouch users.</p>
<p>A short AI summary explains what people praise and complain about, and every claim in it shows how many comments it is based on. You can then compare prices and choose where to buy.</p>
<h2>Our rules</h2>
<ul>
<li><b>Comments are never ranked across platforms.</b> A like on YouTube and an upvote on Reddit are not the same thing, so each platform keeps its own list.</li>
<li><b>We link to the original.</b> Every comment links back to where it was written.</li>
<li><b>Money never changes the order.</b> Some store links are affiliate links, and they are always labelled. They never change the summary, the comments or their order.</li>
</ul>
<h2>Who we are</h2>
<p>Vouch is an independent project based in Italy. The app is in testing and will launch on the App Store first. Questions or feedback are welcome on our <a href="/contact/">contact page</a>.</p>
</div></article>"""
    page("/about/", "About | Vouch", "Vouch is an independent iPhone app from Italy that brings the best real comments about a product into one place.", about, "/about/")

    if EMAIL:
        contact_line = f'<p style="font-size:22px"><a href="mailto:{EMAIL}">{EMAIL}</a></p>'
    else:
        contact_line = '<p class="muted">Our contact email is being set up and will appear here shortly.</p>'
    contact = f"""<article class="wrap narrow article"><span class="kicker">Contact</span><h1>Say hello</h1>
<div class="prose">
<p class="lede">Feedback on the app, a product you want us to cover, a correction to one of our picks, or a business question: we read everything.</p>
{contact_line}
<p class="muted">We usually reply within two working days. Vouch is run from Italy (Europe/Rome time).</p>
</div></article>"""
    page("/contact/", "Contact | Vouch", "Get in touch with the Vouch team.", contact, "/contact/")

    privacy = f"""<article class="wrap narrow article"><span class="kicker">Privacy</span><h1>Privacy policy</h1>
<p class="meta">Last updated {UPDATED}</p>
<div class="prose">
<p>This policy explains what data the Vouch website (this site) and the Vouch iPhone app collect, and why. Vouch is run from Italy and follows the EU General Data Protection Regulation (GDPR).</p>
<h2>This website</h2>
<ul>
<li><b>No accounts, no tracking cookies.</b> This site does not set its own cookies and does not use advertising or analytics trackers.</li>
<li><b>Hosting logs.</b> The site is hosted by Vercel. Like any web host, Vercel processes technical data such as your IP address and browser type to deliver pages and protect against abuse.</li>
<li><b>Affiliate links.</b> When you click a link to Amazon.it or another store, that store may set cookies to record that you came from Vouch. Their own privacy policies apply once you are on their site.</li>
<li><b>Email.</b> If you email us, we use your message and address only to reply, and delete them when they are no longer needed.</li>
</ul>
<h2>The Vouch app</h2>
<ul>
<li><b>Your saved items stay on your phone.</b> Saved products, likes, history and your stores are stored on your device. You can erase them at any time in Settings.</li>
<li><b>Searches.</b> To find products and comments, the app sends your search text to our server. We use it to answer the search and to cache results, not to build a profile of you.</li>
<li><b>Public comments.</b> Vouch shows public comments from other platforms with a link to the original, as allowed by each platform's terms.</li>
</ul>
<h2>Your rights</h2>
<p>You can ask to access, correct or delete any personal data we hold about you, and you can complain to the Italian data protection authority (Garante per la protezione dei dati personali). To make a request, use our <a href="/contact/">contact page</a>.</p>
<h2>Changes</h2>
<p>If this policy changes, we will update this page and the date above.</p>
</div></article>"""
    page("/privacy/", "Privacy policy | Vouch", "How the Vouch website and app handle your data.", privacy)

    disclosure = f"""<article class="wrap narrow article"><span class="kicker">Disclosure</span><h1>Affiliate disclosure</h1>
<div class="prose">
<div class="note" style="font-size:18px"><b>{DISCLOSURE_EN}</b><br><b>{DISCLOSURE_IT}</b></div>
<p>Vouch is a participant in the Amazon EU Associates Programme, an affiliate advertising programme designed to provide a means for sites to earn advertising fees by advertising and linking to Amazon.it.</p>
<p>Some links on this site and in the Vouch app are affiliate links. If you buy something after clicking one, we may earn a small commission at no extra cost to you. Affiliate links are labelled where they appear.</p>
<p>Commissions help keep Vouch free. They never change which products we write about, what we say about them, the AI summary, or the order of comments in the app.</p>
</div></article>"""
    page("/disclosure/", "Affiliate disclosure | Vouch", "How Vouch earns money from affiliate links.", disclosure)

    page("/404", "Page not found | Vouch", "Page not found.", '<div class="wrap article"><h1>Page not found</h1><p class="lede">That page does not exist. <a href="/">Go to the home page</a>.</p></div>')

    urls = ["/", "/picks/", "/about/", "/contact/", "/privacy/", "/disclosure/"] + [f"/picks/{p['slug']}/" for p in PICKS]
    if SITE:
        (OUT / "sitemap.xml").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
            + "".join(f"<url><loc>{SITE}{u}</loc></url>" for u in urls) + "</urlset>\n")
        (OUT / "robots.txt").write_text(f"User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n")
    print("built", len(urls), "pages into", OUT)

if __name__ == "__main__":
    build()
