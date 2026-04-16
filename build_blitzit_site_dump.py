#!/usr/bin/env python3
import csv
import json
import re
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urljoin, urlparse

import requests
from bs4 import BeautifulSoup

ROOT = Path('/mnt/rll/projects/focilo')
OUT = ROOT / 'blitzit-app-reverse-engineering'
RAW = OUT / 'raw'

BASE = 'https://www.blitzit.app/'
ROBOTS = urljoin(BASE, 'robots.txt')
SITEMAP = urljoin(BASE, 'sitemap.xml')
SITEMAP_INDEX = urljoin(BASE, 'sitemap_index.xml')

CORE_PAGES = [
    BASE,
    urljoin(BASE, 'download-blitzit'),
    urljoin(BASE, 'mobile'),
    urljoin(BASE, 'mcp'),
    urljoin(BASE, 'teams'),
    urljoin(BASE, 'help-center/home'),
    urljoin(BASE, 'blog'),
    urljoin(BASE, 'roadmap'),
    urljoin(BASE, 'support/contact'),
]

session = requests.Session()
session.headers.update({
    'User-Agent': 'Mozilla/5.0 (compatible; SiteReverseEngineeringBot/1.0)'
})


def fetch(url: str) -> requests.Response:
    r = session.get(url, timeout=30)
    r.raise_for_status()
    return r

def fetch_best_effort(url: str) -> requests.Response:
    return session.get(url, timeout=30)


def ensure_dirs() -> None:
    RAW.mkdir(parents=True, exist_ok=True)


def parse_segment(url: str) -> str:
    path = urlparse(url).path.strip('/')
    if not path:
        return '(root)'
    return path.split('/')[0]


def unique_keep_order(items):
    seen = set()
    out = []
    for it in items:
        if it in seen:
            continue
        seen.add(it)
        out.append(it)
    return out


def extract_homepage_data(home_html: str):
    soup = BeautifulSoup(home_html, 'html.parser')

    title = soup.title.get_text(strip=True) if soup.title else ''
    desc_el = soup.find('meta', attrs={'name': 'description'})
    meta_desc = desc_el.get('content', '') if desc_el else ''

    links = []
    for a in soup.find_all('a', href=True):
        href = a['href'].strip()
        text = ' '.join(a.get_text(' ', strip=True).split())
        absolute = urljoin(BASE, href)
        is_internal = urlparse(absolute).netloc in ('www.blitzit.app', 'blitzit.app')
        links.append((href, absolute, text, is_internal))

    links = unique_keep_order(links)

    css_blocks = [tag.get_text('\n') for tag in soup.find_all('style')]
    for l in soup.find_all('link', href=True):
        rel = ' '.join(l.get('rel', [])).lower()
        if 'stylesheet' in rel:
            href = l['href']
            if href.startswith('//'):
                href = 'https:' + href
            elif href.startswith('/'):
                href = urljoin(BASE, href)
            try:
                css_blocks.append(fetch(href).text)
            except Exception:
                pass
    css = '\n'.join(css_blocks)

    hexes = [h.lower() for h in re.findall(r'#[0-9a-fA-F]{3,8}\b', css)]
    color_counts = Counter(hexes)

    font_faces = []
    for ff in re.findall(r'@font-face\s*\{([^}]*)\}', css, flags=re.S):
        fam = re.search(r'font-family\s*:\s*["\']?([^;"\']+)', ff)
        src = re.search(r'src\s*:\s*([^;]+);', ff)
        weight = re.search(r'font-weight\s*:\s*([^;]+);', ff)
        style = re.search(r'font-style\s*:\s*([^;]+);', ff)
        font_faces.append({
            'font_family': fam.group(1).strip() if fam else '',
            'src': src.group(1).strip() if src else '',
            'font_weight': weight.group(1).strip() if weight else '',
            'font_style': style.group(1).strip() if style else '',
        })

    json_ld_types = []
    for script in soup.find_all('script', attrs={'type': 'application/ld+json'}):
        text = script.get_text('\n', strip=True)
        json_ld_types.extend(re.findall(r'"@type"\s*:\s*"([^"]+)"', text))

    search_index_meta = soup.find('meta', attrs={'name': 'framer-search-index'})
    search_index_url = search_index_meta.get('content', '') if search_index_meta else ''

    return {
        'title': title,
        'meta_desc': meta_desc,
        'links': links,
        'color_counts': color_counts,
        'font_faces': font_faces,
        'json_ld_types': sorted(set(json_ld_types)),
        'search_index_url': search_index_url,
    }


def parse_sitemap_xml(xml_text: str):
    soup = BeautifulSoup(xml_text, 'xml')
    urls = []
    for u in soup.find_all('url'):
        loc = u.find('loc')
        if loc and loc.text:
            url = loc.text.strip()
            urls.append(url)
    return urls


def build_framer_routes(search_index_url: str):
    if not search_index_url:
        return [], None

    data = fetch(search_index_url).json()
    routes = []

    if isinstance(data, dict):
        for route, obj in data.items():
            if not isinstance(obj, dict):
                continue
            routes.append({
                'route': route,
                'title': obj.get('title', ''),
                'description': obj.get('description', ''),
                'url': obj.get('url', ''),
                'keywords': ', '.join(obj.get('keywords', []) if isinstance(obj.get('keywords', []), list) else []),
                'h1': ' | '.join(unique_keep_order([(' '.join(str(x).split())).strip() for x in obj.get('h1', []) if str(x).strip()])),
                'h2': ' | '.join(unique_keep_order([(' '.join(str(x).split())).strip() for x in obj.get('h2', []) if str(x).strip()])),
                'h3': ' | '.join(unique_keep_order([(' '.join(str(x).split())).strip() for x in obj.get('h3', []) if str(x).strip()])),
            })
    elif isinstance(data, list):
        for item in data:
            if isinstance(item, dict):
                routes.append({
                    'route': item.get('url') or item.get('path') or '',
                    'title': item.get('title', ''),
                    'description': item.get('description', ''),
                    'url': item.get('url', ''),
                    'keywords': '',
                    'h1': '',
                    'h2': '',
                    'h3': '',
                })

    return routes, data


def get_page_headings(url: str):
    try:
        r = session.get(url, timeout=30)
        status = r.status_code
        html = r.text
    except Exception as e:
        return {
            'url': url,
            'status': 'ERR',
            'title': '',
            'description': str(e),
            'h1': '',
            'h2': '',
            'h3': '',
        }

    soup = BeautifulSoup(html, 'html.parser')
    title = soup.title.get_text(' ', strip=True) if soup.title else ''
    desc_el = soup.find('meta', attrs={'name': 'description'})
    desc = desc_el.get('content', '') if desc_el else ''

    def collect(tag):
        vals = []
        for el in soup.find_all(tag):
            t = ' '.join(el.get_text(' ', strip=True).split())
            if t:
                vals.append(t)
        return ' | '.join(unique_keep_order(vals))

    return {
        'url': url,
        'status': status,
        'title': title,
        'description': desc,
        'h1': collect('h1'),
        'h2': collect('h2'),
        'h3': collect('h3'),
    }


def write_csv(path: Path, rows, fieldnames):
    with path.open('w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=fieldnames)
        w.writeheader()
        for row in rows:
            w.writerow(row)


def write_outputs(home_data, sitemap_urls, framer_routes, core_pages_rows):
    now = datetime.now(timezone.utc)
    generated = now.strftime('%Y-%m-%d %H:%M:%S UTC')

    # Raw saves
    (RAW / 'homepage.html').write_text(fetch(BASE).text, encoding='utf-8')
    (RAW / 'robots.txt').write_text(fetch(ROBOTS).text, encoding='utf-8')
    (RAW / 'sitemap.xml').write_text(fetch(SITEMAP).text, encoding='utf-8')
    (RAW / 'sitemap_index.xml').write_text(fetch_best_effort(SITEMAP_INDEX).text, encoding='utf-8')

    if home_data['search_index_url']:
        (RAW / 'framer_search_index.json').write_text(
            json.dumps(fetch(home_data['search_index_url']).json(), ensure_ascii=False),
            encoding='utf-8'
        )

    # sitemap urls csv
    sitemap_rows = []
    for u in sitemap_urls:
        path = urlparse(u).path
        sitemap_rows.append({
            'source': 'sitemap.xml',
            'url': u,
            'path': path,
            'segment': parse_segment(u),
        })
    write_csv(
        OUT / 'sitemap_urls.csv',
        sitemap_rows,
        ['source', 'url', 'path', 'segment']
    )

    # framer routes csv
    framer_rows = []
    for r in framer_routes:
        route = r.get('route', '')
        full = urljoin(BASE, route) if route else ''
        framer_rows.append({
            'route': route,
            'url': full,
            'segment': parse_segment(full) if full else '',
            'title': r.get('title', ''),
            'description': r.get('description', ''),
            'keywords': r.get('keywords', ''),
            'h1': r.get('h1', ''),
            'h2': r.get('h2', ''),
            'h3': r.get('h3', ''),
        })
    write_csv(
        OUT / 'framer_search_index_routes.csv',
        framer_rows,
        ['route', 'url', 'segment', 'title', 'description', 'keywords', 'h1', 'h2', 'h3']
    )

    # structure summary csv
    summary_rows = []

    sitemap_seg = Counter(parse_segment(u) for u in sitemap_urls)
    for seg, count in sitemap_seg.most_common():
        summary_rows.append({'dataset': 'sitemap.xml', 'segment': seg, 'count': count})

    framer_seg = Counter()
    for r in framer_routes:
        route = r.get('route', '')
        full = urljoin(BASE, route) if route else ''
        framer_seg[parse_segment(full)] += 1
    for seg, count in framer_seg.most_common():
        summary_rows.append({'dataset': 'framer_search_index', 'segment': seg, 'count': count})

    write_csv(
        OUT / 'site_structure_summary.csv',
        summary_rows,
        ['dataset', 'segment', 'count']
    )

    # homepage links csv
    link_rows = []
    for href, absolute, text, is_internal in home_data['links']:
        link_rows.append({
            'href_raw': href,
            'url_absolute': absolute,
            'is_internal': is_internal,
            'segment': parse_segment(absolute) if is_internal else '',
            'anchor_text': text,
        })
    write_csv(
        OUT / 'homepage_links.csv',
        link_rows,
        ['href_raw', 'url_absolute', 'is_internal', 'segment', 'anchor_text']
    )

    # core pages headings csv
    write_csv(
        OUT / 'core_pages_headings.csv',
        core_pages_rows,
        ['url', 'status', 'title', 'description', 'h1', 'h2', 'h3']
    )

    # colors csv
    color_rows = []
    for color, count in home_data['color_counts'].most_common():
        role = 'accent' if color in {'#ef82ef', '#6f98e8', '#55d9c6', '#b5d982'} else 'neutral_or_other'
        color_rows.append({
            'color_hex': color,
            'count_in_css': count,
            'role_guess': role,
        })
    write_csv(
        OUT / 'color_palette.csv',
        color_rows,
        ['color_hex', 'count_in_css', 'role_guess']
    )

    # fonts csv
    font_rows = home_data['font_faces']
    write_csv(
        OUT / 'font_inventory.csv',
        font_rows,
        ['font_family', 'font_weight', 'font_style', 'src']
    )

    # sources md
    sources = [
        BASE,
        ROBOTS,
        SITEMAP,
        SITEMAP_INDEX,
        home_data['search_index_url'] or '(missing)'
    ]
    (OUT / 'sources.md').write_text(
        '\n'.join([
            '# Source Registry',
            '',
            f'- Generated: {generated}',
            '',
            '## Primary URLs',
            *[f'- {s}' for s in sources],
            '',
            '## Raw Files',
            '- `raw/homepage.html`',
            '- `raw/robots.txt`',
            '- `raw/sitemap.xml`',
            '- `raw/sitemap_index.xml`',
            '- `raw/framer_search_index.json`',
            ''
        ]),
        encoding='utf-8'
    )

    # flow map md
    flow_md = '\n'.join([
        '# Blitzit Site Flow',
        '',
        f'_Generated: {generated}_',
        '',
        '## Funnel',
        '1. Acquisition via SEO content (`/blog/*`, `/comparisons/*`, `/adhd`, `/pomodoro-timer`).',
        '2. Product consideration on `/`, `/mcp`, `/teams`, `/mobile`.',
        '3. Conversion through CTA to `/download-blitzit` and in-page pricing sections.',
        '4. Retention/support via `/help-center/home`, `/support/contact`, `/changelog`, `/roadmap`.',
        '',
        '## Mermaid',
        '```mermaid',
        'flowchart LR',
        '  A[SEO Entry: Blog/Comparisons] --> B[Homepage]',
        '  B --> C[MCP Page]',
        '  B --> D[Teams Page]',
        '  B --> E[Mobile Page]',
        '  B --> F[Download Page]',
        '  C --> F',
        '  D --> F',
        '  E --> F',
        '  B --> G[Pricing Section]',
        '  B --> H[Help Center]',
        '  H --> I[Support Contact]',
        '```',
        ''
    ])
    (OUT / 'flow_map.md').write_text(flow_md, encoding='utf-8')

    # README
    top_colors = home_data['color_counts'].most_common(12)
    top_segments = Counter(parse_segment(u) for u in sitemap_urls).most_common(10)

    readme_lines = [
        '# Blitzit Site Reverse Engineering Bundle',
        '',
        f'_Generated: {generated}_',
        '',
        '## Included Files',
        '- `sitemap_urls.csv`: URLs from official sitemap.',
        '- `framer_search_index_routes.csv`: Routes and metadata from Framer search index.',
        '- `site_structure_summary.csv`: Segment-level URL counts by dataset.',
        '- `homepage_links.csv`: Extracted links from homepage.',
        '- `core_pages_headings.csv`: H1/H2/H3/title/description for core pages.',
        '- `color_palette.csv`: CSS color frequencies and rough role guess.',
        '- `font_inventory.csv`: Font-face inventory from page CSS.',
        '- `flow_map.md`: High-level acquisition-to-conversion flow.',
        '- `sources.md`: Source registry and raw captures.',
        '- `raw/`: downloaded raw files for reproducibility.',
        '',
        '## Quick Stats',
        f'- Sitemap URL count: {len(sitemap_urls)}',
        f'- Framer indexed routes: {len(framer_routes)}',
        f'- Homepage extracted links: {len(home_data["links"])}',
        f'- Distinct CSS hex colors: {len(home_data["color_counts"])}',
        '',
        '## Top Sitemap Segments',
    ]
    readme_lines += [f'- `{seg}`: {count}' for seg, count in top_segments]
    readme_lines += [
        '',
        '## Top CSS Colors (Homepage + linked CSS)',
    ]
    readme_lines += [f'- `{color}`: {count}' for color, count in top_colors]
    readme_lines += [
        '',
        '## Notes',
        '- Site is built in Framer and includes analytics pixels (GTM/GA, Mixpanel, Meta, Reddit).',
        '- `/pricing` returned 404 during discovery; pricing is presented as in-page anchors on primary pages.',
        ''
    ]

    (OUT / 'README.md').write_text('\n'.join(readme_lines), encoding='utf-8')


def update_worklog():
    worklog = ROOT / 'WORKLOG.md'
    now = datetime.now(timezone.utc).strftime('%Y-%m-%d %H:%M:%S UTC')

    entry = '\n'.join([
        f'## {now}',
        '- Created `blitzit-app-reverse-engineering/` bundle for `https://www.blitzit.app`.',
        '- Added raw captures (`homepage`, `robots`, `sitemap`, `sitemap_index`, Framer search index).',
        '- Exported CSV datasets: sitemap URLs, Framer routes, structure summary, homepage links, core headings, colors, fonts.',
        '- Added documentation files: `README.md`, `flow_map.md`, `sources.md`.',
        '- Added `build_blitzit_site_dump.py` to regenerate the bundle.',
        ''
    ])

    if worklog.exists():
        existing = worklog.read_text(encoding='utf-8')
    else:
        existing = '\n'.join([
            '# Worklog',
            '',
            'Persistent action summary for continuity across shutdowns/restarts.',
            'Add a new timestamped section for each substantial task.',
            ''
        ])

    worklog.write_text(existing.rstrip() + '\n\n' + entry, encoding='utf-8')


def main():
    ensure_dirs()

    home_html = fetch(BASE).text
    home_data = extract_homepage_data(home_html)

    sitemap_urls = parse_sitemap_xml(fetch(SITEMAP).text)
    framer_routes, _ = build_framer_routes(home_data['search_index_url'])

    core_pages_rows = [get_page_headings(u) for u in CORE_PAGES]

    write_outputs(home_data, sitemap_urls, framer_routes, core_pages_rows)
    update_worklog()


if __name__ == '__main__':
    main()
