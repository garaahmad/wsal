"""Lightweight, zero-native-dependency PDF 1.4 report generator for AccessBridge exports."""

from __future__ import annotations

from datetime import datetime, timezone


def _escape_pdf_text(text: str) -> str:
    ascii_safe = text.encode("ascii", errors="replace").decode("ascii")
    return ascii_safe.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


def build_simple_pdf_report(*, title: str, lines: list[str]) -> bytes:
    """Produces a valid single- or multi-page PDF 1.4 binary with clean typography."""
    generated_at = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    all_lines = [
        f"AccessBridge Operational Export — {title}",
        f"Generated: {generated_at}",
        "-" * 74,
        *lines,
    ]

    lines_per_page = 44
    pages_lines = [
        all_lines[i : i + lines_per_page]
        for i in range(0, max(1, len(all_lines)), lines_per_page)
    ]

    objects: list[bytes] = []

    def add_obj(body: bytes) -> int:
        objects.append(body)
        return len(objects)

    # Reserve IDs: 1 = Catalog, 2 = Pages, 3 = Font
    add_obj(b"")  # placeholder Catalog (1)
    add_obj(b"")  # placeholder Pages (2)
    font_id = add_obj(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")

    page_ids: list[int] = []
    for page_index, chunk in enumerate(pages_lines, start=1):
        stream_ops: list[str] = ["BT", "/F1 10 Tf", "50 760 Td", "15 TL"]
        for line_idx, raw_line in enumerate(chunk):
            safe = _escape_pdf_text(raw_line[:110])
            if line_idx == 0:
                stream_ops.append(f"({safe}) Tj")
            else:
                stream_ops.append(f"T* ({safe}) Tj")
        footer = _escape_pdf_text(f"Page {page_index} of {len(pages_lines)} | AccessBridge")
        stream_ops.append(f"0 -20 Td ({footer}) Tj")
        stream_ops.append("ET")
        stream_bytes = "\n".join(stream_ops).encode("latin-1")

        content_id = add_obj(
            f"<< /Length {len(stream_bytes)} >>\nstream\n".encode("ascii")
            + stream_bytes
            + b"\nendstream"
        )
        page_id = add_obj(
            (
                f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
                f"/Resources << /Font << /F1 {font_id} 0 R >> >> "
                f"/Contents {content_id} 0 R >>"
            ).encode("ascii")
        )
        page_ids.append(page_id)

    kids_refs = " ".join(f"{pid} 0 R" for pid in page_ids)
    objects[0] = b"<< /Type /Catalog /Pages 2 0 R >>"
    objects[1] = f"<< /Type /Pages /Kids [{kids_refs}] /Count {len(page_ids)} >>".encode(
        "ascii"
    )

    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets: list[int] = [0]
    for obj_num, body in enumerate(objects, start=1):
        offsets.append(len(out))
        out.extend(f"{obj_num} 0 obj\n".encode("ascii"))
        out.extend(body)
        out.extend(b"\nendobj\n")

    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objects) + 1}\n".encode("ascii"))
    out.extend(b"0000000000 65535 f \n")
    for offset in offsets[1:]:
        out.extend(f"{offset:010d} 00000 n \n".encode("ascii"))

    out.extend(
        (
            f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\n"
            f"startxref\n{xref_pos}\n%%EOF\n"
        ).encode("ascii")
    )
    return bytes(out)
