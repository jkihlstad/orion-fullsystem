import os, re, json, time, hashlib
from dataclasses import dataclass
from typing import Iterable, List, Dict, Optional, Tuple
from pathlib import Path

import numpy as np
import requests
from dotenv import load_dotenv

load_dotenv()

INCLUDE_EXTS = {
    ".swift", ".ts", ".tsx", ".js", ".json", ".md", ".toml", ".sql", ".yaml", ".yml"
}

EXCLUDE_DIRS = {
    ".git", "node_modules", "DerivedData", ".next", "dist", "build", "Pods", ".xcworkspace",
    ".xcodeproj/xcuserdata"
}

def is_excluded(path: Path) -> bool:
    parts = set(path.parts)
    return any(p in EXCLUDE_DIRS for p in parts)

def file_ok(path: Path) -> bool:
    if is_excluded(path):
        return False
    if path.is_dir():
        return False
    if path.suffix.lower() not in INCLUDE_EXTS:
        return False
    # skip huge files
    try:
        if path.stat().st_size > 2_000_000:  # 2MB
            return False
    except Exception:
        return False
    return True

def sha1(s: str) -> str:
    return hashlib.sha1(s.encode("utf-8", errors="ignore")).hexdigest()

def load_repos_config(cfg_path: str) -> Dict:
    with open(cfg_path, "r", encoding="utf-8") as f:
        return json.load(f)

def read_text(path: Path) -> str:
    # tolerant read
    try:
        return path.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        return path.read_text(encoding="latin-1", errors="ignore")

def chunk_text(text: str, chunk_chars: int = 1600, overlap: int = 200) -> List[Tuple[int, int, str]]:
    """
    Returns list of (start_char, end_char, chunk_str)
    """
    text = text.replace("\r\n", "\n")
    n = len(text)
    if n <= chunk_chars:
        return [(0, n, text)]
    chunks = []
    start = 0
    while start < n:
        end = min(n, start + chunk_chars)
        chunk = text[start:end]
        chunks.append((start, end, chunk))
        if end == n:
            break
        start = max(0, end - overlap)
    return chunks

def estimate_line_range(text: str, start_char: int, end_char: int) -> Tuple[int, int]:
    prefix = text[:start_char]
    chunk = text[start_char:end_char]
    start_line = prefix.count("\n") + 1
    end_line = start_line + chunk.count("\n")
    return start_line, end_line

def detect_language(ext: str) -> str:
    return {
        ".swift": "swift",
        ".ts": "typescript",
        ".tsx": "typescript",
        ".js": "javascript",
        ".json": "json",
        ".md": "markdown",
        ".toml": "toml",
        ".sql": "sql",
        ".yaml": "yaml",
        ".yml": "yaml",
    }.get(ext.lower(), "text")

def extract_symbols(text: str, lang: str) -> List[str]:
    syms = set()
    if lang == "swift":
        # rough symbol extraction
        for pat in [
            r"\bclass\s+([A-Za-z_]\w*)",
            r"\bstruct\s+([A-Za-z_]\w*)",
            r"\benum\s+([A-Za-z_]\w*)",
            r"\bprotocol\s+([A-Za-z_]\w*)",
            r"\bfunc\s+([A-Za-z_]\w*)\s*\(",
        ]:
            for m in re.finditer(pat, text):
                syms.add(m.group(1))
    elif lang in ("typescript", "javascript"):
        for pat in [
            r"\bexport\s+(?:default\s+)?class\s+([A-Za-z_]\w*)",
            r"\bexport\s+(?:default\s+)?function\s+([A-Za-z_]\w*)",
            r"\bexport\s+type\s+([A-Za-z_]\w*)",
            r"\bexport\s+interface\s+([A-Za-z_]\w*)",
            r"\bclass\s+([A-Za-z_]\w*)",
            r"\bfunction\s+([A-Za-z_]\w*)\s*\(",
        ]:
            for m in re.finditer(pat, text):
                syms.add(m.group(1))
    return sorted(syms)[:25]

class OpenRouterEmbedder:
    def __init__(self):
        self.api_key = os.getenv("OPENROUTER_API_KEY", "")
        self.base_url = os.getenv("OPENROUTER_BASE_URL", "https://openrouter.ai/api/v1")
        self.model = os.getenv("OPENROUTER_EMBED_MODEL", "text-embedding-3-large")

        if not self.api_key:
            raise RuntimeError("Missing OPENROUTER_API_KEY in .env")

    def embed(self, texts: List[str]) -> List[List[float]]:
        """
        Uses OpenRouter embeddings endpoint.
        """
        url = f"{self.base_url}/embeddings"
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": self.model,
            "input": texts,
        }
        r = requests.post(url, headers=headers, json=payload, timeout=60)
        if r.status_code >= 300:
            raise RuntimeError(f"OpenRouter embeddings error {r.status_code}: {r.text[:4000]}")
        data = r.json()
        # expected: data["data"][i]["embedding"]
        return [row["embedding"] for row in data["data"]]

def cosine_sim(a: np.ndarray, b: np.ndarray) -> float:
    denom = (np.linalg.norm(a) * np.linalg.norm(b)) + 1e-12
    return float(np.dot(a, b) / denom)

def now_ms() -> int:
    return int(time.time() * 1000)
