from __future__ import annotations

import html as html_lib
import json
import re
from dataclasses import dataclass
from typing import Any
from urllib.parse import urlencode, urljoin, urlparse

import httpx
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.config import get_settings
from app.core.errors import AppError
from app.core.security import validate_external_url
from app.db.models import Ingredient
from app.integrations.llm.client import get_llm_client, sanitize_untrusted_text
from app.modules.nutrition.engine import convert_to_grams

FILIPINO_ALIAS_MAP: dict[str, str] = {
    "bawang": "garlic",
    "sibuyas": "onion",
    "kamatis": "tomato",
    "luya": "ginger",
    "talong": "eggplant",
    "manok": "chicken breast",
    "pitso ng manok": "chicken breast",
    "hita ng manok": "chicken thigh",
    "baboy": "pork kasim",
    "kasim": "pork kasim",
    "liempo": "pork liempo",
    "baka": "beef sirloin",
    "toyo": "soy sauce",
    "suka": "vinegar",
    "patis": "fish sauce",
    "mantika": "cooking oil",
    "itlog": "egg",
    "bigas": "white rice",
    "kanin": "white rice",
    "tokwa": "tofu",
    "munggo": "mung beans",
    "kamote": "sweet potato",
    "kalabasa": "squash",
    "ampalaya": "bitter melon",
    "kangkong": "water spinach",
    "malunggay": "moringa leaves",
    "sayote": "chayote",
    "saba": "saba banana",
    "calamansi": "calamansi",
    "kalamansi": "calamansi",
    "bangus": "milkfish",
    "tilapia": "tilapia",
    "galunggong": "mackerel scad",
    "sardinas": "canned sardines",
    "mani": "peanuts",
    "pandesal": "pandesal",
}

JSON_LD_SCRIPT_RE = re.compile(
    r'<script[^>]+type=["\']application/ld\+json["\'][^>]*>(.*?)</script>',
    re.IGNORECASE | re.DOTALL,
)

ISO_DURATION_RE = re.compile(r"PT(?:(\d+)H)?(?:(\d+)M)?", re.IGNORECASE)

QTY_UNIT_LINE_RE = re.compile(
    r"^\s*[-•*]?\s*(\d+(?:\.\d+)?|\d+/\d+)\s*"
    r"(kg|g|grams?|ml|l|cups?|tasa|tbsp|tablespoons?|kutsara|tsp|teaspoons?|kutsarita|"
    r"sandok|piraso|pcs?|pieces?|cloves?|butil|cans?|packs?|slices?)?\s+(?:of\s+)?(.+?)\s*$",
    re.IGNORECASE,
)


def detect_platform(url: str | None) -> str:
    if not url:
        return "manual_caption"
    host = (urlparse(url).hostname or "").lower()
    if "tiktok.com" in host or "vm.tiktok" in host or "vt.tiktok" in host:
        return "tiktok"
    if "instagram.com" in host or "instagr.am" in host:
        return "instagram"
    if "facebook.com" in host or "fb.watch" in host or "fb.com" in host:
        return "facebook"
    if "youtube.com" in host or "youtu.be" in host:
        return "youtube"
    return "website"


def resolve_redirect_url_safely(url: str, *, timeout: float | None = None) -> str:
    """Resolve HTTP redirects while validating every hop against SSRF rules."""
    settings = get_settings()
    req_timeout = timeout or settings.import_timeout_seconds
    current_url = validate_external_url(url, resolve_dns=True)
    headers = {"User-Agent": "TakalRecipeImporter/1.0 (+https://takal.ph)"}

    with httpx.Client(timeout=req_timeout, follow_redirects=False) as client:
        for _ in range(4):
            with client.stream("GET", current_url, headers=headers) as resp:
                if resp.status_code in (301, 302, 303, 307, 308):
                    location = resp.headers.get("location")
                    if not location:
                        break
                    current_url = validate_external_url(urljoin(current_url, location), resolve_dns=True)
                    continue
                return current_url
    return current_url


def fetch_oembed_caption(url: str, platform: str, *, timeout: float | None = None) -> str | None:
    """Best-effort public oEmbed lookup for TikTok and YouTube links."""
    if platform not in ("tiktok", "youtube"):
        return None
    settings = get_settings()
    req_timeout = timeout or settings.import_timeout_seconds

    target_url = url
    host = (urlparse(url).hostname or "").lower()
    if platform == "tiktok" and (host.startswith("vt.") or host.startswith("vm.") or "/t/" in urlparse(url).path):
        try:
            target_url = resolve_redirect_url_safely(url, timeout=req_timeout)
        except Exception:
            target_url = url

    if platform == "tiktok":
        oembed_url = f"https://www.tiktok.com/oembed?{urlencode({'url': target_url})}"
    else:
        oembed_url = f"https://www.youtube.com/oembed?{urlencode({'url': target_url, 'format': 'json'})}"

    headers = {"User-Agent": "TakalRecipeImporter/1.0 (+https://takal.ph)", "Accept": "application/json"}
    try:
        with httpx.Client(timeout=req_timeout, follow_redirects=False) as client:
            resp = client.get(oembed_url, headers=headers)
            if resp.status_code != 200 or len(resp.content) > settings.import_max_response_bytes:
                return None
            payload = resp.json()
            title = str(payload.get("title") or "").strip()
            return title or None
    except Exception:
        return None


def fetch_url_safely(
    url: str,
    *,
    max_bytes: int | None = None,
    timeout: float | None = None,
    user_agent: str | None = None,
) -> str:
    """SSRF-safe HTTP fetcher blocking private IPs, redirects to internal hosts, and oversized bodies."""
    settings = get_settings()
    byte_limit = max_bytes or settings.import_max_response_bytes
    req_timeout = timeout or settings.import_timeout_seconds

    current_url = validate_external_url(url, resolve_dns=True)
    headers = {
        "User-Agent": user_agent or "TakalRecipeImporter/1.0 (+https://takal.ph)",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    }

    with httpx.Client(timeout=req_timeout, follow_redirects=False) as client:
        for _ in range(4):
            with client.stream("GET", current_url, headers=headers) as resp:
                if resp.status_code in (301, 302, 303, 307, 308):
                    location = resp.headers.get("location")
                    if not location:
                        break
                    current_url = validate_external_url(urljoin(current_url, location), resolve_dns=True)
                    continue
                if resp.status_code >= 400:
                    raise AppError(
                        "import_fetch_failed",
                        f"Remote site returned HTTP {resp.status_code}.",
                        status_code=502,
                    )
                chunks: list[bytes] = []
                total = 0
                for chunk in resp.iter_bytes():
                    total += len(chunk)
                    if total > byte_limit:
                        raise AppError(
                            "import_response_too_large",
                            f"Remote response exceeded {byte_limit} bytes limit.",
                            status_code=413,
                        )
                    chunks.append(chunk)
                return b"".join(chunks).decode("utf-8", errors="replace")

    raise AppError("import_too_many_redirects", "Too many redirects while fetching URL.", status_code=400)


def _parse_iso_minutes(value: Any) -> int | None:
    if isinstance(value, int):
        return value
    if not isinstance(value, str):
        return None
    m = ISO_DURATION_RE.search(value)
    if not m:
        return None
    hours = int(m.group(1) or 0)
    mins = int(m.group(2) or 0)
    return hours * 60 + mins


def _parse_servings(value: Any) -> float | None:
    if isinstance(value, (int, float)) and value > 0:
        return float(value)
    if isinstance(value, list) and value:
        return _parse_servings(value[0])
    if isinstance(value, str):
        m = re.search(r"(\d+(?:\.\d+)?)", value)
        if m:
            return float(m.group(1))
    return None


def _parse_fraction(token: str) -> float:
    if "/" in token:
        num, den = token.split("/", 1)
        return float(num) / max(float(den), 1.0)
    return float(token)


def parse_ingredient_line(line: str) -> dict[str, Any]:
    cleaned = line.strip()
    m = QTY_UNIT_LINE_RE.match(cleaned)
    if m:
        qty = _parse_fraction(m.group(1))
        unit = (m.group(2) or "piraso").lower()
        name = m.group(3).strip().rstrip(",")
        return {"raw": cleaned, "name": name, "quantity": qty, "unit": unit}
    return {"raw": cleaned, "name": cleaned.lstrip("-•* "), "quantity": 1.0, "unit": "piraso"}


def extract_json_ld_recipe(html: str) -> dict[str, Any] | None:
    """Extract Schema.org Recipe object from HTML JSON-LD scripts."""
    for match in JSON_LD_SCRIPT_RE.finditer(html):
        raw_json = match.group(1).strip()
        try:
            data = json.loads(raw_json)
        except json.JSONDecodeError:
            continue

        nodes: list[dict[str, Any]] = []
        if isinstance(data, dict):
            if "@graph" in data and isinstance(data["@graph"], list):
                nodes.extend(n for n in data["@graph"] if isinstance(n, dict))
            else:
                nodes.append(data)
        elif isinstance(data, list):
            nodes.extend(n for n in data if isinstance(n, dict))

        for node in nodes:
            node_type = node.get("@type")
            types = node_type if isinstance(node_type, list) else [node_type]
            if any(isinstance(t, str) and t.lower() == "recipe" for t in types):
                raw_ings = node.get("recipeIngredient") or []
                parsed_ings = [parse_ingredient_line(str(x)) for x in raw_ings if str(x).strip()]

                raw_steps = node.get("recipeInstructions") or []
                steps: list[str] = []
                if isinstance(raw_steps, str):
                    steps = [s.strip() for s in raw_steps.splitlines() if s.strip()]
                elif isinstance(raw_steps, list):
                    for s in raw_steps:
                        if isinstance(s, str) and s.strip():
                            steps.append(s.strip())
                        elif isinstance(s, dict):
                            txt = s.get("text") or s.get("name")
                            if isinstance(txt, str) and txt.strip():
                                steps.append(txt.strip())

                return {
                    "title": str(node.get("name") or "").strip() or None,
                    "description": str(node.get("description") or "").strip() or None,
                    "servings": _parse_servings(node.get("recipeYield")),
                    "prep_minutes": _parse_iso_minutes(node.get("prepTime")),
                    "cook_minutes": _parse_iso_minutes(node.get("cookTime")),
                    "ingredients": parsed_ings,
                    "steps": steps,
                }
    return None


def extract_tiktok_universal_caption(html: str) -> str | None:
    """Extract TikTok video caption from __UNIVERSAL_DATA_FOR_REHYDRATION__ script JSON."""
    m = re.search(
        r'<script[^>]+id\s*=\s*["\']__UNIVERSAL_DATA_FOR_REHYDRATION__["\'][^>]*>(.*?)</script>',
        html,
        re.IGNORECASE | re.DOTALL,
    )
    if not m:
        return None
    try:
        root = json.loads(m.group(1).strip())
    except json.JSONDecodeError:
        return None
    if not isinstance(root, dict):
        return None
    scope = root.get("__DEFAULT_SCOPE__")
    if not isinstance(scope, dict):
        return None
    detail = scope.get("webapp.reflow.video.detail") or scope.get("webapp.video-detail")
    if not isinstance(detail, dict):
        return None
    item_struct = (detail.get("itemInfo") or {}).get("itemStruct") if isinstance(detail.get("itemInfo"), dict) else None
    desc = str(item_struct.get("desc") or "").strip() if isinstance(item_struct, dict) else ""
    if not desc and isinstance(detail.get("shareMeta"), dict):
        desc = str(detail["shareMeta"].get("desc") or "").strip()
    return desc or None


def extract_open_graph_text(html: str) -> str | None:
    """Extract OpenGraph / standard meta title and description as fallback caption text."""

    def _first_meta(names: list[str]) -> str | None:
        for name in names:
            escaped = re.escape(name)
            patterns = (
                rf'<meta[^>]+(?:property|name)\s*=\s*["\']{escaped}["\'][^>]+content\s*=\s*["\']([^"\']+)["\']',
                rf'<meta[^>]+content\s*=\s*["\']([^"\']+)["\'][^>]+(?:property|name)\s*=\s*["\']{escaped}["\']',
            )
            for pat in patterns:
                m = re.search(pat, html, re.IGNORECASE)
                if m:
                    val = html_lib.unescape(m.group(1)).strip()
                    if val:
                        return val
        return None

    title = _first_meta(["og:title", "twitter:title"])
    if not title:
        t_m = re.search(r"<title[^>]*>(.*?)</title>", html, re.IGNORECASE | re.DOTALL)
        if t_m:
            title = html_lib.unescape(t_m.group(1)).strip()

    description = _first_meta(["og:description", "twitter:description", "description"])
    parts = [p for p in (title, description) if p]
    if not parts:
        return None
    if len(parts) == 2 and parts[0] == parts[1]:
        return parts[0]
    return "\n".join(parts)


def parse_caption_deterministically(raw_text: str) -> dict[str, Any]:
    """Fallback deterministic parser for TikTok/Instagram/YouTube captions and transcripts."""
    sanitized = sanitize_untrusted_text(raw_text)
    lines = [ln.strip() for ln in sanitized.splitlines() if ln.strip()]

    title: str | None = None
    ingredients: list[dict[str, Any]] = []
    steps: list[str] = []
    servings: float | None = None

    section = "header"
    for line in lines:
        low = line.lower()
        if "[redacted_directive]" in low:
            continue
        if re.match(r"^(ingredients?|sangkap)\s*:?$", low):
            section = "ingredients"
            continue
        if re.match(r"^(steps?|instructions?|directions?|paraan|procedure)\s*:?$", low):
            section = "steps"
            continue
        serv_m = re.search(r"(?:serves|servings|yield)\s*:?\s*(\d+)", low)
        if serv_m:
            servings = float(serv_m.group(1))
            continue

        if section == "header":
            if title is None and not line.startswith("#"):
                title = line.lstrip("# ").strip()[:160]
            elif QTY_UNIT_LINE_RE.match(line):
                ingredients.append(parse_ingredient_line(line))
        elif section == "ingredients":
            if re.match(r"^\d+\.\s+", line) and not QTY_UNIT_LINE_RE.match(line):
                section = "steps"
                steps.append(re.sub(r"^\d+\.\s+", "", line))
            else:
                ingredients.append(parse_ingredient_line(line))
        elif section == "steps":
            steps.append(re.sub(r"^\d+[.)]\s*", "", line))

    return {
        "title": title,
        "description": None,
        "servings": servings or 2.0,
        "prep_minutes": 15,
        "cook_minutes": 25,
        "ingredients": ingredients,
        "steps": steps,
    }


def resolve_ingredient_entity(
    raw_name: str,
    catalog: list[Ingredient],
) -> tuple[Ingredient | None, str]:
    """Match an ingredient phrase to a canonical Ingredient using Filipino/English aliases."""
    norm = re.sub(r"[^a-z0-9\s]", " ", raw_name.lower()).strip()
    norm = re.sub(r"\s+", " ", norm)

    # Check explicit Filipino alias map first
    mapped_term = norm
    for alias, eng in FILIPINO_ALIAS_MAP.items():
        if norm == alias or re.search(rf"\b{re.escape(alias)}\b", norm):
            mapped_term = eng
            break

    # Exact canonical / filipino / alias match
    for ing in catalog:
        candidates = [
            ing.canonical_name.lower(),
            (ing.filipino_name or "").lower(),
            ing.slug.replace("_", " ").lower(),
            *(a.lower() for a in (ing.aliases or [])),
        ]
        if norm in candidates or mapped_term in candidates:
            return ing, "directly_extracted"

    # Substring match (prefer longer canonical names to match "chicken breast" before "chicken")
    sorted_cat = sorted(catalog, key=lambda x: len(x.canonical_name), reverse=True)
    for ing in sorted_cat:
        terms = [ing.canonical_name.lower(), (ing.filipino_name or "").lower(), *(a.lower() for a in (ing.aliases or []))]
        for term in terms:
            if term and len(term) >= 3 and (term in norm or term in mapped_term):
                return ing, "ai_inferred"

    return None, "missing"


@dataclass
class ImportPipelineResult:
    source_platform: str
    extracted_draft: dict[str, Any]
    field_confidence: dict[str, str]
    status: str = "pending_review"
    error_message: str | None = None


def run_import_pipeline(
    db: Session,
    *,
    source_url: str | None = None,
    raw_caption_text: str | None = None,
    html_override: str | None = None,
) -> ImportPipelineResult:
    platform = detect_platform(source_url)
    draft: dict[str, Any] | None = None
    confidence: dict[str, str] = {}

    # 1. Prioritize Schema.org JSON-LD when URL or HTML is available
    html_content = html_override
    oembed_caption: str | None = None
    if html_content is None and source_url:
        # Always validate URL for SSRF even if social platform falls back to caption
        validate_external_url(source_url, resolve_dns=(platform in ("website", "tiktok", "youtube")))
        if platform == "website":
            html_content = fetch_url_safely(source_url)
        elif platform == "tiktok" and not raw_caption_text:
            try:
                mobile_ua = (
                    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) "
                    "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
                )
                html_content = fetch_url_safely(source_url, user_agent=mobile_ua)
            except Exception:
                html_content = None
            if not html_content or not extract_tiktok_universal_caption(html_content):
                oembed_caption = fetch_oembed_caption(source_url, platform)
        elif platform == "youtube" and not raw_caption_text:
            oembed_caption = fetch_oembed_caption(source_url, platform)

    og_fallback_text: str | None = None
    if html_content:
        json_ld = extract_json_ld_recipe(html_content)
        if json_ld and (json_ld.get("title") or json_ld.get("ingredients")):
            draft = json_ld
            confidence = {
                "title": "structured_metadata" if json_ld.get("title") else "missing",
                "servings": "structured_metadata" if json_ld.get("servings") else "ai_inferred",
                "prep_minutes": "structured_metadata" if json_ld.get("prep_minutes") is not None else "missing",
                "cook_minutes": "structured_metadata" if json_ld.get("cook_minutes") is not None else "missing",
                "ingredients": "structured_metadata" if json_ld.get("ingredients") else "missing",
                "steps": "structured_metadata" if json_ld.get("steps") else "missing",
            }
        else:
            og_fallback_text = (
                extract_tiktok_universal_caption(html_content)
                or extract_open_graph_text(html_content)
            )

    # 2. Fall back to caption/transcript extraction (LLM if configured, else deterministic parser)
    effective_caption = "\n".join(
        p for p in (oembed_caption, og_fallback_text, raw_caption_text) if p and p.strip()
    ) or None
    if draft is None and effective_caption:
        llm = get_llm_client()
        llm_data = llm.extract_recipe_from_text(
            untrusted_text=effective_caption,
            source_platform=platform,
        )
        if llm_data and (llm_data.get("title") or llm_data.get("ingredients")):
            draft = llm_data
            confidence = {
                "title": "ai_inferred" if llm_data.get("title") else "missing",
                "servings": "ai_inferred" if llm_data.get("servings") else "missing",
                "prep_minutes": "ai_inferred" if llm_data.get("prep_minutes") is not None else "missing",
                "cook_minutes": "ai_inferred" if llm_data.get("cook_minutes") is not None else "missing",
                "ingredients": "ai_inferred" if llm_data.get("ingredients") else "missing",
                "steps": "ai_inferred" if llm_data.get("steps") else "missing",
            }
        else:
            draft = parse_caption_deterministically(effective_caption)
            confidence = {
                "title": "directly_extracted" if draft.get("title") else "missing",
                "servings": "directly_extracted" if draft.get("servings") else "ai_inferred",
                "prep_minutes": "ai_inferred",
                "cook_minutes": "ai_inferred",
                "ingredients": "directly_extracted" if draft.get("ingredients") else "missing",
                "steps": "directly_extracted" if draft.get("steps") else "missing",
            }

    if draft is None:
        return ImportPipelineResult(
            source_platform=platform,
            extracted_draft={"title": None, "servings": 2.0, "ingredients": [], "steps": []},
            field_confidence={
                "title": "missing",
                "servings": "missing",
                "ingredients": "missing",
                "steps": "missing",
            },
            status="pending_review",
            error_message=(
                "Could not extract structured recipe automatically. Paste caption or ingredients to complete import."
            ),
        )

    # 3. Resolve ingredients against catalog with Filipino/English aliases
    catalog = list(
        db.scalars(select(Ingredient).options(selectinload(Ingredient.units))).all()
    )
    resolved_ingredients: list[dict[str, Any]] = []
    for item in draft.get("ingredients") or []:
        name = str(item.get("name") or item.get("raw") or "").strip()
        qty = float(item.get("quantity") or 1.0)
        unit = str(item.get("unit") or "piraso").strip()
        ing_obj, match_conf = resolve_ingredient_entity(name, catalog)
        unit_map = {u.unit_name: u.grams_per_unit for u in ing_obj.units} if ing_obj else {}
        try:
            grams = convert_to_grams(qty, unit, unit_map)
        except ValueError:
            grams = qty * 50.0
        resolved_ingredients.append(
            {
                "raw": item.get("raw") or f"{qty} {unit} {name}",
                "name": name,
                "quantity": qty,
                "unit": unit,
                "grams": round(grams, 2),
                "ingredient_id": ing_obj.id if ing_obj else None,
                "canonical_name": ing_obj.canonical_name if ing_obj else None,
                "confidence": match_conf,
            }
        )

    draft["ingredients"] = resolved_ingredients
    draft.setdefault("servings", 2.0)
    draft.setdefault("prep_minutes", 15)
    draft.setdefault("cook_minutes", 25)
    draft.setdefault("steps", [])

    return ImportPipelineResult(
        source_platform=platform,
        extracted_draft=draft,
        field_confidence=confidence,
        status="pending_review",
    )
