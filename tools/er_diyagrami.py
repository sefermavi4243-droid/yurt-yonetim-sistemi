import math
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from matplotlib.patches import Ellipse, Polygon, Rectangle  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent

ENT_FILL, ENT_EDGE = "#ccccff", "#6b6bb5"
ATT_FILL, ATT_EDGE = "#a6f07a", "#4f9a2a"
REL_FILL, REL_EDGE = "#cc33cc", "#8a1f8a"
FONT = "Arial"

# varlık: (x, y, [(nitelik, açı, uzaklık, tür)])  tür: "k" anahtar, "d" türetilmiş, "" normal
ENTITIES = {
    "UNIVERSITE": (1.9, 13.0, [("UniversiteID", 150, 1.8, "k"), ("UniversiteAdi", 75, 1.7, ""), ("Sehir", 250, 1.6, "")]),
    "OGRENCI": (9.0, 13.0, [("OgrenciID", 165, 2.3, "k"), ("TCKimlikNo", 140, 2.6, ""), ("AdSoyad", 105, 2.4, ""),
                            ("Cinsiyet", 92, 1.7, ""), ("DogumTarihi", 38, 2.5, ""), ("Telefon", 12, 2.9, ""),
                            ("Durum", 200, 2.3, ""), ("Bolum", 335, 2.4, "")]),
    "YATAK": (19.5, 13.0, [("YatakID", 240, 1.6, "k"), ("YatakNo", 290, 1.7, ""), ("Durum", 330, 2.6, "")]),
    "ODA": (25.0, 13.0, [("OdaID", 260, 1.8, "k"), ("OdaNo", 300, 2.3, ""), ("Kat", 335, 2.2, ""), ("Durum", 215, 2.1, "")]),
    "BLOK": (31.6, 13.0, [("BlokID", 90, 1.5, "k"), ("BlokAdi", 50, 1.8, ""), ("Cinsiyet", 320, 1.8, ""),
                          ("KatSayisi", 0, 2.4, "")]),
    "ODA_TIPI": (25.0, 19.2, [("OdaTipID", 160, 2.4, "k"), ("TipAdi", 110, 1.6, ""), ("Kapasite", 60, 1.8, ""),
                              ("AylikUcret", 20, 2.4, "")]),
    "ODA_DEGISIKLIGI": (15.5, 19.8, [("DegisiklikID", 150, 2.6, "k"), ("Tarih", 90, 1.4, ""), ("Gerekce", 35, 2.4, "")]),
    "TAHAKKUK": (3.0, 7.2, [("TahakkukID", 150, 2.1, "k"), ("Donem", 195, 2.1, ""), ("Tutar", 230, 1.8, ""),
                            ("SonOdemeTarihi", 100, 1.6, ""), ("Durum", 320, 2.0, "")]),
    "ODEME": (3.0, 2.2, [("OdemeID", 160, 2.2, "k"), ("Tutar", 200, 2.2, ""), ("OdemeTarihi", 250, 1.5, ""),
                         ("OdemeYontemi", 330, 2.4, ""), ("MakbuzNo", 15, 2.5, "d")]),
    "GIRIS_CIKIS": (9.0, 4.6, [("HareketID", 200, 2.3, "k"), ("HareketTipi", 245, 1.8, ""), ("Zaman", 300, 1.8, ""),
                               ("Kapi", 340, 2.0, "")]),
    "IZIN": (15.0, 7.0, [("IzinID", 60, 1.5, "k"), ("IzinTuru", 195, 2.4, ""), ("BaslangicTarihi", 262, 1.6, ""),
                         ("BitisTarihi", 320, 2.6, ""), ("Durum", 345, 2.2, "")]),
    "AYRILIS": (14.5, 2.2, [("AyrilisID", 180, 2.6, "k"), ("AyrilisTarihi", 230, 1.6, ""), ("AyrilisNedeni", 320, 2.4, "")]),
    "PERSONEL": (24.0, 6.4, [("PersonelID", 85, 1.7, "k"), ("TCKimlikNo", 40, 2.6, ""), ("AdSoyad", 125, 2.8, ""),
                             ("Telefon", 20, 2.6, ""), ("Maas", 340, 2.3, ""), ("Aktif", 300, 1.8, "")]),
    "UNVAN": (31.6, 6.4, [("UnvanID", 90, 1.4, "k"), ("UnvanAdi", 270, 1.4, "")]),
    "PERSONEL_GOREVI": (27.0, 1.6, [("GorevID", 180, 2.6, "k"), ("GorevTanimi", 215, 2.6, ""), ("Oncelik", 270, 1.2, ""),
                                    ("SonTarih", 320, 2.4, ""), ("Durum", 10, 2.6, "")]),
    "ISLEM_LOGU": (33.2, 19.6, [("LogID", 145, 1.7, "k"), ("TabloAdi", 205, 1.8, ""), ("IslemTipi", 270, 1.3, ""),
                                ("Zaman", 90, 1.3, "")]),
}

# AdSoyad bileşik nitelik: (sahibi, nitelik) -> alt nitelikler
COMPOSITE = {("OGRENCI", "AdSoyad"): [("Ad", 140, 1.3), ("Soyad", 75, 1.1)],
             ("PERSONEL", "AdSoyad"): [("Ad", 150, 1.2), ("Soyad", 95, 1.0)]}

# ilişki: (ad, x, y, varlık1, kard1, varlık2, kard2, [nitelikler])
RELATIONS = [
    ("OKUR", 5.3, 13.0, "OGRENCI", "m", "UNIVERSITE", "1", []),
    ("KALIR", 14.2, 13.0, "OGRENCI", "m", "YATAK", "m", [("BaslangicTarihi", 70, 1.7), ("BitisTarihi", 290, 1.5)]),
    ("ICERIR", 22.3, 13.0, "ODA", "1", "YATAK", "m", []),
    ("BULUNUR", 28.3, 13.0, "ODA", "m", "BLOK", "1", []),
    ("TIPINDE", 25.0, 16.2, "ODA", "m", "ODA_TIPI", "1", []),
    ("DEGISTIRIR", 11.5, 17.2, "OGRENCI", "1", "ODA_DEGISIKLIGI", "m", []),
    ("ESKI", 17.6, 16.6, "ODA_DEGISIKLIGI", "m", "YATAK", "1", []),
    ("YENI", 21.4, 17.6, "ODA_DEGISIKLIGI", "m", "YATAK", "1", []),
    ("BORCLANIR", 5.4, 9.8, "OGRENCI", "1", "TAHAKKUK", "m", []),
    ("ODENIR", 3.0, 4.7, "TAHAKKUK", "1", "ODEME", "m", []),
    ("GECER", 9.0, 8.6, "OGRENCI", "1", "GIRIS_CIKIS", "m", []),
    ("TALEP_EDER", 12.4, 9.8, "OGRENCI", "1", "IZIN", "m", []),
    ("AYRILIR", 11.6, 5.6, "OGRENCI", "1", "AYRILIS", "1", []),
    ("ONAYLAR", 19.6, 7.0, "PERSONEL", "1", "IZIN", "m", []),
    ("ISLER", 19.6, 2.2, "PERSONEL", "1", "AYRILIS", "m", []),
    ("ONAY_VERIR", 17.0, 10.5, "PERSONEL", "1", "ODA_DEGISIKLIGI", "m", []),
    ("SAHIPTIR", 28.3, 6.4, "PERSONEL", "m", "UNVAN", "1", []),
    ("ATANIR", 24.0, 3.4, "PERSONEL", "1", "PERSONEL_GOREVI", "m", []),
    ("SORUMLU", 31.6, 9.6, "BLOK", "1", "PERSONEL_GOREVI", "m", []),
]

EW, EH = 2.9, 0.75      # varlık kutusu
RW, RH = 2.3, 1.1       # ilişki dörtgeni


def att_size(text):
    return max(1.25, 0.13 * len(text) + 0.45), 0.5


def polar(x, y, ang, r):
    a = math.radians(ang)
    return x + r * math.cos(a), y + r * math.sin(a)


def oval(ax, x, y, text, kind=""):
    w, h = att_size(text)
    ax.add_patch(Ellipse((x, y), w, h, fc=ATT_FILL, ec=ATT_EDGE, lw=0.8, ls="--" if kind == "d" else "-", zorder=3))
    ax.text(x, y, text, ha="center", va="center", fontsize=6.6, family=FONT, zorder=4)
    if kind == "k":
        tw = 0.105 * len(text)
        ax.plot([x - tw / 2, x + tw / 2], [y - 0.13, y - 0.13], color="black", lw=0.6, zorder=4)


def line(ax, p, q, **kw):
    ax.plot([p[0], q[0]], [p[1], q[1]], color=kw.get("color", "#333333"), lw=kw.get("lw", 0.8), zorder=1)


def main():
    fig, ax = plt.subplots(figsize=(17, 10.5))
    ax.set_xlim(-1.2, 36.2)
    ax.set_ylim(-0.4, 22.4)
    ax.set_aspect("equal")
    ax.axis("off")

    # nitelikler
    for name, (x, y, atts) in ENTITIES.items():
        for a, ang, r, kind in atts:
            px, py = polar(x, y, ang, r)
            line(ax, (x, y), (px, py), color=ATT_EDGE, lw=0.7)
            oval(ax, px, py, a, kind)
            for sub, sang, sr in COMPOSITE.get((name, a), []):
                sx, sy = polar(px, py, sang, sr)
                line(ax, (px, py), (sx, sy), color=ATT_EDGE, lw=0.7)
                oval(ax, sx, sy, sub)

    # ilişkiler
    for rname, x, y, e1, c1, e2, c2, atts in RELATIONS:
        for e, card in ((e1, c1), (e2, c2)):
            ex, ey = ENTITIES[e][:2]
            line(ax, (x, y), (ex, ey))
            # kardinalite etiketi: varlık kutusunun kenarına yakın
            dx, dy = x - ex, y - ey
            d = math.hypot(dx, dy) or 1
            t = min(abs((EW / 2 + 0.35) / dx) if dx else 9, abs((EH / 2 + 0.3) / dy) if dy else 9)
            lx, ly = ex + dx * t, ey + dy * t
            nx, ny = -dy / d * 0.22, dx / d * 0.22
            ax.text(lx + nx, ly + ny, card, ha="center", va="center", fontsize=7.5, family=FONT, zorder=5)
        for a, ang, r in atts:
            px, py = polar(x, y, ang, r)
            line(ax, (x, y), (px, py), color=ATT_EDGE, lw=0.7)
            oval(ax, px, py, a)
        ax.add_patch(Polygon([(x - RW / 2, y), (x, y + RH / 2), (x + RW / 2, y), (x, y - RH / 2)],
                             fc=REL_FILL, ec=REL_EDGE, lw=0.8, zorder=3))
        ax.text(x, y, rname.replace("_", " "), ha="center", va="center", fontsize=6.3, family=FONT,
                color="white", zorder=4)

    # varlıklar
    for name, (x, y, _) in ENTITIES.items():
        w = max(EW, 0.21 * len(name) + 0.3)
        ax.add_patch(Rectangle((x - w / 2, y - EH / 2), w, EH, fc=ENT_FILL, ec=ENT_EDGE, lw=0.9, zorder=3))
        ax.text(x, y, name, ha="center", va="center", fontsize=7.8, family=FONT, zorder=4)

    ax.text(-0.4, 22.0, "Yurt Yönetim Sistemi - ER Diyagramı", fontsize=11, family=FONT, va="top")

    out = ROOT / "docs" / "ER_Diyagrami.png"
    fig.savefig(out, dpi=200, bbox_inches="tight", facecolor="white")
    fig.savefig(out.with_suffix(".pdf"), bbox_inches="tight", facecolor="white")
    print("Kaydedildi:", out)


if __name__ == "__main__":
    main()
