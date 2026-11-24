#!/usr/bin/env python3
"""Builds assets/data/cities.json, the offline city list used by the
location search, from GeoNames data (https://www.geonames.org, CC BY 4.0).

Usage:
    python3 tool/build_cities.py <dir> [output]

<dir> must contain these files from https://download.geonames.org/export/dump/
    cities15000.zip         towns with 15,000+ people
    alternateNamesV2.zip    names in other languages (Arabic, French)
    countryInfo.txt
    admin1CodesASCII.txt    regions (wilayas, provinces, states)

Output format (compact to keep the app small):
    {
      "countries": {"DZ": "الجزائر", ...},
      "regions":   {"DZ.01": "أدرار", ...},
      "cities":    [[arabic, english, french, regionKey, lat, lng, population], ...]
    }
Empty strings mean "no name in that language". The country code is the part of
regionKey before the dot.
"""

import csv
import io
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
import zipfile

csv.field_size_limit(sys.maxsize)

LANGS = ("ar", "fr")

# Arab League countries: for these, a town without a tagged Arabic name falls
# back to an Arabic-script spelling from the cities file itself.
ARAB_COUNTRIES = {
    "DZ", "MA", "TN", "LY", "EG", "SD", "MR", "SA", "AE", "QA", "KW", "BH",
    "OM", "YE", "JO", "PS", "LB", "SY", "IQ", "SO", "DJ", "KM",
}
# Letters used in Persian / Urdu but not Arabic; skip spellings with them
NON_ARABIC_LETTERS = set("پچژگکیۀےہٹڈڑںھ")


def arabic_fallback(alternatenames):
    for n in alternatenames.split(","):
        n = n.strip()
        if not n or NON_ARABIC_LETTERS & set(n):
            continue
        if any("\u0600" <= ch <= "\u06ff" for ch in n) and not any(
            ch.isascii() and ch.isalpha() for ch in n
        ):
            return n
    return ""


def read_tsv(lines):
    for line in lines:
        if not line or line.startswith("#"):
            continue
        yield line.rstrip("\n").split("\t")


def main():
    src = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else "assets/data/cities.json"

    # Cities
    cities = []
    with zipfile.ZipFile(os.path.join(src, "cities15000.zip")) as z:
        with z.open("cities15000.txt") as f:
            for r in read_tsv(io.TextIOWrapper(f, encoding="utf-8")):
                cities.append(
                    {
                        "id": r[0],
                        "en": r[2] or r[1],
                        "ar_fallback": arabic_fallback(r[3])
                        if r[8] in ARAB_COUNTRIES
                        else "",
                        "lat": round(float(r[4]), 4),
                        "lng": round(float(r[5]), 4),
                        "cc": r[8],
                        "region": f"{r[8]}.{r[10]}",
                        "pop": int(r[14] or 0),
                    }
                )

    # Countries (geonameid -> code) and regions (geonameid -> key)
    country_en, country_ids = {}, {}
    with open(os.path.join(src, "countryInfo.txt"), encoding="utf-8") as f:
        for r in read_tsv(f):
            country_en[r[0]] = r[4]
            if r[16]:
                country_ids[r[16]] = r[0]

    region_en, region_ids = {}, {}
    with open(os.path.join(src, "admin1CodesASCII.txt"), encoding="utf-8") as f:
        for r in read_tsv(f):
            region_en[r[0]] = r[2] or r[1]
            region_ids[r[3]] = r[0]

    wanted = {c["id"] for c in cities} | set(country_ids) | set(region_ids)

    # Best Arabic / French name per place: preferred name first, skipping
    # colloquial and historic ones.
    best = {}  # (geonameid, lang) -> (score, name)
    wiki = {}  # geonameid -> English Wikipedia title
    with zipfile.ZipFile(os.path.join(src, "alternateNamesV2.zip")) as z:
        with z.open("alternateNamesV2.txt") as f:
            for r in read_tsv(io.TextIOWrapper(f, encoding="utf-8")):
                gid, lang, name = r[1], r[2], r[3]
                if (
                    lang == "link"
                    and gid in wanted
                    and name.startswith("https://en.wikipedia.org/wiki/")
                ):
                    wiki[gid] = urllib.parse.unquote(name.rsplit("/", 1)[1])
                    continue
                if lang not in LANGS or gid not in wanted:
                    continue
                preferred, short, colloquial, historic = (
                    r[4] == "1",
                    r[5] == "1",
                    r[6] == "1",
                    r[7] == "1",
                )
                if colloquial or historic:
                    continue
                score = (2 if preferred else 0) + (1 if short else 0)
                key = (gid, lang)
                if key not in best or score > best[key][0]:
                    best[key] = (score, name)

    def name(gid, lang):
        hit = best.get((gid, lang))
        return hit[1] if hit else ""

    countries = {
        code: name(gid, "ar") or country_en.get(code, code)
        for gid, code in country_ids.items()
    }
    regions = {}
    for gid, key in region_ids.items():
        regions[key] = name(gid, "ar") or region_en[key]

    # Towns in Arab countries that GeoNames has no Arabic name for: use the
    # Arabic title of their Wikipedia article
    missing = [
        c["id"]
        for c in cities
        if c["cc"] in ARAB_COUNTRIES
        and not name(c["id"], "ar")
        and not c["ar_fallback"]
        and c["id"] in wiki
    ]
    from_wiki = wikipedia_arabic_titles(
        {gid: wiki[gid] for gid in missing}, os.path.join(src, "wiki_ar.json")
    )
    print(f"{len(from_wiki)}/{len(missing)} Arabic names found on Wikipedia")

    rows = []
    for c in sorted(cities, key=lambda c: -c["pop"]):
        ar = name(c["id"], "ar") or c["ar_fallback"] or from_wiki.get(c["id"], "")
        fr = name(c["id"], "fr")
        rows.append(
            [
                ar,
                c["en"],
                fr if fr != c["en"] else "",
                c["region"] if c["region"] in regions else f"{c['cc']}.",
                c["lat"],
                c["lng"],
                c["pop"],
            ]
        )

    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(
            {"countries": countries, "regions": regions, "cities": rows},
            f,
            ensure_ascii=False,
            separators=(",", ":"),
        )

    with_ar = sum(1 for r in rows if r[0])
    print(f"{len(rows)} cities ({with_ar} with Arabic names) -> {out}")
    print(f"{os.path.getsize(out) / 1e6:.1f} MB")


def wikipedia_arabic_titles(titles, cache_path):
    """geonameid -> Arabic Wikipedia title (without "(...)" qualifiers),
    looked up from English titles. Results are cached in cache_path."""
    cache = {}
    if os.path.exists(cache_path):
        with open(cache_path, encoding="utf-8") as f:
            cache = json.load(f)
    todo = [t for t in set(titles.values()) if t not in cache]
    for i in range(0, len(todo), 50):
        batch = todo[i : i + 50]
        query = urllib.parse.urlencode(
            {
                "action": "query",
                "prop": "langlinks",
                "lllang": "ar",
                "lllimit": "max",
                "redirects": "1",
                "format": "json",
                "titles": "|".join(batch),
            }
        )
        req = urllib.request.Request(
            "https://en.wikipedia.org/w/api.php?" + query,
            headers={"User-Agent": "deen-app-city-list-builder/1.0"},
        )
        with urllib.request.urlopen(req, timeout=30) as resp:
            data = json.load(resp)["query"]
        # Map requested titles through normalisation and redirects
        alias = {t: t for t in batch}
        for key in ("normalized", "redirects"):
            for m in data.get(key, []):
                for orig, cur in alias.items():
                    if cur == m["from"]:
                        alias[orig] = m["to"]
        found = {}
        for page in data.get("pages", {}).values():
            for ll in page.get("langlinks", []):
                found[page["title"]] = re.sub(r"\s*\(.*?\)\s*$", "", ll["*"])
        for orig, cur in alias.items():
            cache[orig] = found.get(cur, "")
        time.sleep(0.5)
    with open(cache_path, "w", encoding="utf-8") as f:
        json.dump(cache, f, ensure_ascii=False)
    # Some articles are about the surrounding province / district / commune
    strip = re.compile(r"^(ولاية|دائرة|بلدية)\s+")
    return {
        gid: strip.sub("", cache[t]) for gid, t in titles.items() if cache.get(t)
    }


if __name__ == "__main__":
    main()
