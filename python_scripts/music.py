import argparse
import json
import re
import shutil
import sys
from pathlib import Path

from yt_dlp import YoutubeDL
from yt_dlp.utils import DownloadError, sanitize_filename

FEAT_RE = re.compile(r"\s+(?:ft|feat|featuring)\b\.?\s+.*$", re.IGNORECASE)
HAS_FEAT_RE = re.compile(r"\b(?:ft|feat|featuring)\b\.?", re.IGNORECASE)
NOISE_RE = re.compile(
    r"\s*[-–—:]?\s*\b(?:video oficial|official (?:music )?video|official audio|audio oficial|"
    r"lyric video|lyrics|letra|videoclip|hd|4k)\b.*$",
    re.IGNORECASE,
)


def check_dependencies() -> None:
    """Avisa si faltan ffmpeg o deno (necesarios para evitar errores 403)."""
    if not shutil.which("ffmpeg"):
        print("ERROR: no se encontró ffmpeg. Instálalo (brew install ffmpeg) y vuelve a intentar.")
        sys.exit(1)
    if not shutil.which("deno"):
        print("Aviso: no se encontró deno. YouTube suele devolver 403 sin él (brew install deno).")


def strip_brackets(text: str) -> str:
    """Quita todo lo que esté entre (), [] o {}."""
    previous = None
    while previous != text:
        previous = text
        text = re.sub(r"\([^()]*\)|\[[^\[\]]*\]|\{[^{}]*\}", "", text)
    return text


def clean_song_title(title: str, track: str | None = None, order: str = "auto") -> str:
    """Devuelve solo el nombre de la canción.

    - Si YouTube trae el campo `track` (videos con metadata musical), se usa ese.
    - Si no, se limpia el título: se quitan paréntesis/corchetes, textos como
      "Video Oficial", los "ft./feat." y el nombre del artista.

    order: "auto" (adivina), "artist-song" (Artista - Canción) o "song-artist" (Canción - Artista).
    """
    if track:
        song = FEAT_RE.sub("", strip_brackets(track))
        song = re.sub(r"\s+", " ", song).strip(" -–—_.")
        return song or track

    song = strip_brackets(title)

    # "Shrek | Hallelujah" -> "Hallelujah"
    if "|" in song:
        song = [p.strip() for p in song.split("|") if p.strip()][-1]

    # "Canción - Artista / Video Oficial" -> descarta lo que va después de " / "
    song = song.split(" / ")[0]

    # Separa artista y canción
    parts = re.split(r"\s+[-–—]\s+", song, maxsplit=1)
    if len(parts) == 2:
        left, right = parts[0].strip(), parts[1].strip()
        if order == "artist-song":
            song = right
        elif order == "song-artist":
            song = left
        else:  # auto: si la derecha trae "ft./feat." es el artista, así que la canción va a la izquierda
            song = left if HAS_FEAT_RE.search(right) and not HAS_FEAT_RE.search(left) else right

    song = FEAT_RE.sub("", song)
    song = NOISE_RE.sub("", song)
    song = re.sub(r"\s+", " ", song).strip(" -–—_.")
    return song or title


def build_common_opts(args: argparse.Namespace) -> dict:
    """Opciones compartidas entre la extracción y la descarga."""
    opts: dict = {
        "quiet": not args.verbose,
        "verbose": args.verbose,
        "no_warnings": not args.verbose,
        "js_runtimes": {"deno": {}},
        "remote_components": ["ejs:github"],
        "extractor_args": {"youtube": {"player_client": args.client}},
        "retries": 10,
        "fragment_retries": 10,
        "extractor_retries": 5,
        "socket_timeout": 30,
    }
    if args.cookies_browser:
        opts["cookiesfrombrowser"] = (args.cookies_browser,)
    elif args.cookies_file:
        opts["cookiefile"] = args.cookies_file
    return opts


def extract_playlist_entries(playlist_url: str, common_opts: dict, max_items: int | None = None) -> list[dict]:
    """Obtiene los videos de una playlist sin descargarlos (las radios RD... se tratan como un solo video)."""
    opts = dict(common_opts)
    if "list=RD" in playlist_url:
        print("Aviso: se detectó una radio/mix (RD...). Se tratará solo como video semilla.")
        opts["noplaylist"] = True
    else:
        opts["extract_flat"] = "in_playlist"
        opts["playlistend"] = max_items

    with YoutubeDL(opts) as ydl:
        info = ydl.extract_info(playlist_url, download=False)

    if not info:
        return []

    entries: list[dict] = []
    for item in info.get("entries") or [info]:
        if not item:
            continue
        vid = item.get("id")
        url = item.get("webpage_url") or item.get("url")
        if vid and (not url or not url.startswith("http")):
            url = f"https://www.youtube.com/watch?v={vid}"
        if vid and url:
            entries.append({"id": vid, "title": item.get("title") or vid, "url": url})

    return entries[:max_items] if max_items else entries


def load_state(state_path: Path) -> set[str]:
    if not state_path.exists():
        return set()
    try:
        data = json.loads(state_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        print("Aviso: state.json está corrupto, se empezará de cero.")
        return set()
    return set(data.get("completed_ids", []))


def save_state(state_path: Path, completed_ids: set[str]) -> None:
    payload = {"completed_ids": sorted(completed_ids)}
    state_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")


def unique_path(path: Path) -> Path:
    """Si ya existe una canción con ese nombre, agrega (2), (3)..."""
    if not path.exists():
        return path
    n = 2
    while True:
        candidate = path.with_name(f"{path.stem} ({n}){path.suffix}")
        if not candidate.exists():
            return candidate
        n += 1


def rename_to_song_name(info: dict, entry: dict, out_dir: Path, order: str, raw_title: bool) -> Path:
    """Renombra el MP3 descargado para que solo tenga el nombre de la canción."""
    downloads = info.get("requested_downloads") or []
    filepath = Path(downloads[0]["filepath"]) if downloads and downloads[0].get("filepath") else out_dir / f"{entry['id']}.mp3"

    if raw_title:
        name = info.get("title") or entry["title"]
    else:
        name = clean_song_title(info.get("title") or entry["title"], info.get("track"), order)

    target = out_dir / f"{sanitize_filename(name)}{filepath.suffix}"
    if target == filepath:
        return filepath
    target = unique_path(target)
    filepath.rename(target)
    return target


def download_mp3(
    entries: list[dict],
    out_dir: Path,
    state_path: Path,
    common_opts: dict,
    bitrate: str,
    sleep_min: int,
    sleep_max: int,
    order: str,
    raw_title: bool,
) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    completed = load_state(state_path)

    pending = [e for e in entries if e["id"] not in completed]
    print(f"Total detectados: {len(entries)} | Pendientes: {len(pending)}")

    ydl_opts = {
        **common_opts,
        "format": "bestaudio/best",
        # Nombre temporal; al terminar se renombra solo con el nombre de la canción
        "outtmpl": str(out_dir / "%(id)s.%(ext)s"),
        "noplaylist": True,
        "ignoreerrors": False,  # así detectamos bien los fallos por video
        "sleep_interval": sleep_min,
        "max_sleep_interval": sleep_max,
        "http_chunk_size": 10 * 1024 * 1024,  # descarga en trozos de 10 MB
        "postprocessors": [
            {
                "key": "FFmpegExtractAudio",
                "preferredcodec": "mp3",
                "preferredquality": bitrate,
            }
        ],
    }

    ok, failed = 0, []
    with YoutubeDL(ydl_opts) as ydl:
        for entry in pending:
            print(f"Procesando: {entry['title']} ({entry['id']})")
            try:
                info = ydl.extract_info(entry["url"], download=True)
                final_path = rename_to_song_name(info, entry, out_dir, order, raw_title)
            except DownloadError as exc:
                msg = str(exc).splitlines()[-1] if str(exc) else "error desconocido"
                print(f"  Falló: {entry['id']} -> {msg}")
                failed.append(entry["id"])
                if "403" in msg or "Sign in" in msg or "bot" in msg.lower():
                    print("  Sugerencia: usa --cookies-browser chrome y actualiza yt-dlp.")
                continue
            except OSError as exc:
                print(f"  Se descargó pero no se pudo renombrar: {exc}")
                failed.append(entry["id"])
                continue

            print(f"  Guardado como: {final_path.name}")
            completed.add(entry["id"])
            save_state(state_path, completed)
            ok += 1

    print(f"\nListo. Descargados: {ok} | Fallidos: {len(failed)}")
    if failed:
        print("Se reintentarán en la próxima corrida:", ", ".join(failed))


def main() -> int:
    parser = argparse.ArgumentParser(description="Extrae URLs de una playlist y descarga MP3 con ffmpeg.")
    parser.add_argument("url", help="URL de la playlist o video de YouTube")
    parser.add_argument("--out", default="./audio_mp3", help="Carpeta de salida")
    parser.add_argument("--state", default="./state.json", help="Archivo para evitar duplicados")
    parser.add_argument("--max-items", type=int, default=20, help="Límite por ejecución")
    parser.add_argument("--bitrate", default="192", help="Bitrate MP3 (ej. 128, 192, 320)")
    parser.add_argument(
        "--title-order",
        choices=["auto", "artist-song", "song-artist"],
        default="auto",
        help="Formato de los títulos: 'Artista - Canción' o 'Canción - Artista' (por defecto adivina)",
    )
    parser.add_argument("--raw-title", action="store_true", help="Usar el título completo sin limpiar")
    parser.add_argument(
        "--cookies-browser",
        choices=["chrome", "firefox", "safari", "edge", "brave", "chromium", "opera"],
        help="Usar las cookies de este navegador (ayuda mucho contra el 403)",
    )
    parser.add_argument("--cookies-file", help="Ruta a un cookies.txt (alternativa a --cookies-browser)")
    parser.add_argument(
        "--client",
        nargs="+",
        default=["default", "web_safari"],
        help="Clientes de YouTube a usar (ej. default web_safari tv ios)",
    )
    parser.add_argument("--sleep-min", type=int, default=5, help="Pausa mínima entre videos (s)")
    parser.add_argument("--sleep-max", type=int, default=15, help="Pausa máxima entre videos (s)")
    parser.add_argument("--verbose", action="store_true", help="Mostrar log detallado de yt-dlp")
    args = parser.parse_args()

    check_dependencies()
    common_opts = build_common_opts(args)

    try:
        entries = extract_playlist_entries(args.url, common_opts, max_items=args.max_items)
    except DownloadError as exc:
        print(f"No se pudo leer la playlist: {exc}")
        return 1

    if not entries:
        print("No se encontraron videos (revisa si la playlist es privada, está vacía o tiene ID incompleto).")
        return 1

    Path("queue.json").write_text(json.dumps(entries, indent=2, ensure_ascii=False), encoding="utf-8")
    download_mp3(
        entries,
        Path(args.out),
        Path(args.state),
        common_opts,
        bitrate=args.bitrate,
        sleep_min=args.sleep_min,
        sleep_max=args.sleep_max,
        order=args.title_order,
        raw_title=args.raw_title,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
