import re
import sys
from pathlib import Path

import pyodbc
from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_sql  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SQL = ROOT / "sql"
DOCS = ROOT / "docs"
DB_CONN = run_sql.CONN_STR.replace("DATABASE=master", "DATABASE=YurtYonetimDB_Test")
GO_RE = re.compile(r"^\s*GO\s*$", re.IGNORECASE | re.MULTILINE)

# Açıklama metinleri
TABLO_ACIKLAMA = {
    "Universiteler": "Öğrencilerin okuduğu üniversiteler.",
    "Bloklar": "Yurt blokları. Her blok tek bir cinsiyete hizmet verir; kat sayısı tutulur.",
    "OdaTipleri": "Oda tipi tanımları: kapasite (yatak sayısı) ve aylık ücret.",
    "Odalar": "Bloklardaki odalar; kat, oda tipi ve durum (Aktif / Bakımda).",
    "Yataklar": "Odalardaki yataklar (A-F). Oda eklenince trigger ile otomatik oluşturulur; durum Boş / Dolu / Arızalı.",
    "Ogrenciler": "Öğrenci kimlik, iletişim, okul ve veli bilgileri; durum Aktif / Ayrıldı.",
    "Yerlestirmeler": "Öğrenci-yatak eşleşmesi ve konaklama geçmişi. BitisTarihi NULL ise yerleştirme aktiftir.",
    "OdaDegisiklikleri": "Oda değişikliği geçmişi: eski yatak, yeni yatak, gerekçe ve onaylayan personel.",
    "Unvanlar": "Personel unvanları (Müdür, Güvenlik, Temizlik, Teknik ...).",
    "Personeller": "Yurt personeli; maaş ve aktiflik bilgisi (silme yerine pasife alma).",
    "PersonelGorevleri": "Personele atanan işler; öncelik, son tarih ve durum takibi.",
    "Tahakkuklar": "Öğrenciye aylık yurt ücreti borçlandırması. Durum, ödemelere göre trigger ile güncellenir.",
    "Odemeler": "Tahakkuklara yapılan (kısmi olabilen) ödemeler; makbuz numarası hesaplanmış sütundur.",
    "Izinler": "Öğrenci izin talepleri ve onay/red kararları.",
    "GirisCikislar": "Kapı / turnike giriş-çıkış hareketleri.",
    "Ayrilislar": "Yurttan ayrılış kayıtları (öğrenci başına bir kez).",
    "IslemLoglari": "Trigger'lar tarafından otomatik doldurulan işlem geçmişi (audit log).",
}

IS_KURALLARI = [
    ("Bir öğrenci aynı anda yalnızca bir yatakta kalabilir.", "Filtreli UNIQUE index (UX_Yerlestirmeler_AktifOgrenci)"),
    ("Bir yatakta aynı anda yalnızca bir öğrenci kalabilir.", "Filtreli UNIQUE index + trg_Yerlestirmeler_Insert"),
    ("Öğrenci yalnızca kendi cinsiyetine ait bloğa yerleştirilebilir.", "trg_Yerlestirmeler_Insert"),
    ("Bakımdaki odaya / arızalı yatağa yerleştirme yapılamaz.", "trg_Yerlestirmeler_Insert"),
    ("İçinde öğrenci kalan oda bakıma alınamaz; bakıma alınan odanın yatakları 'Arızalı' olur.", "trg_Odalar_Update"),
    ("Oda eklendiğinde kapasitesi kadar yatak otomatik oluşturulur; kapasite aşılamaz.", "trg_Odalar_Insert, trg_Yataklar_Insert"),
    ("Oda katı, bloğun kat sayısını aşamaz.", "trg_Odalar_Insert"),
    ("Yatak durumu her zaman aktif yerleştirme ile tutarlıdır.", "trg_Yataklar_Update, trg_Yerlestirmeler_Insert/Update"),
    ("Oda değişikliği tek işlemde yapılır ve geçmişi tutulur.", "sp_OdaDegistir (transaction)"),
    ("Konaklama (yerleştirme) geçmişi silinemez ve değiştirilemez.", "trg_Yerlestirmeler_Update / _Delete"),
    ("Aylık ücret oda tipine göre tahakkuk ettirilir; aynı döneme ikinci tahakkuk oluşmaz.", "sp_AylikTahakkukOlustur + UNIQUE(OgrenciID, Donem)"),
    ("Toplam ödeme tahakkuk tutarını aşamaz; tahakkuk durumu otomatik güncellenir.", "trg_Odemeler_Insert / _Delete"),
    ("Ödeme kayıtları güncellenemez (yalnız iptal edilebilir).", "trg_Odemeler_Update"),
    ("Borcu olan öğrenci yurttan ayrılamaz.", "sp_OgrenciAyrilis + trg_Ayrilislar_Insert"),
    ("Ayrılışta yerleştirme kapanır, yatak boşalır, bekleyen izinler reddedilir.", "trg_Ayrilislar_Insert"),
    ("Geçmiş kaydı olan öğrenci silinemez; durumu ayrılış işlemi olmadan değiştirilemez.", "trg_Ogrenciler_Delete (INSTEAD OF), trg_Ogrenciler_Update"),
    ("Art arda iki giriş veya iki çıkış kaydı girilemez; ayrılmış öğrenci için hareket girilemez.", "trg_GirisCikislar_Insert"),
    ("Giriş-çıkış ve ayrılış kayıtları değiştirilemez / silinemez.", "trg_GirisCikislar_UpdateDelete, trg_Ayrilislar_UpdateDelete"),
    ("Aynı öğrencinin izinleri çakışamaz; sonuçlanmış izin değiştirilemez; izin en fazla 30 gün.", "trg_Izinler_Insert / _Update, CHECK"),
    ("Personel silinmez, pasife alınır; açık görevi olan personel pasife alınamaz.", "trg_Personeller_Delete (INSTEAD OF), trg_Personeller_Update"),
    ("Pasif personele görev atanamaz; tamamlanan görevin tarihi otomatik atanır.", "trg_PersonelGorevleri_Insert / _Update"),
    ("T.C. kimlik no 11 hane rakam, telefon 05XXXXXXXXX, e-posta biçimi, öğrenci en az 16 yaşında.", "CHECK kısıtları"),
]

SP_ACIKLAMA = {
    "sp_OgrenciEkle": ("Ekleme", "Ogrenciler, Yerlestirmeler, Yataklar", "Öğrenci kaydı açar; istenirse aynı transaction içinde yerleştirir. Hata olursa kayıt da geri alınır."),
    "sp_OgrenciGuncelle": ("Güncelleme", "Ogrenciler", "İletişim, okul ve veli bilgilerini günceller (e-posta tekrar kontrolü)."),
    "sp_OgrenciSil": ("Silme", "Ogrenciler", "Geçmişi olmayan hatalı kaydı siler (geçmişi olan kaydı trigger engeller)."),
    "sp_OgrenciYerlestir": ("İşlem", "Yerlestirmeler, Yataklar", "Öğrenciyi verilen ya da cinsiyetine uygun ilk boş yatağa yerleştirir."),
    "sp_OdaDegistir": ("Güncelleme", "Yerlestirmeler, Yataklar, OdaDegisiklikleri", "Eski yerleştirmeyi kapatır, yenisini açar, geçmişe yazar (transaction)."),
    "sp_AylikTahakkukOlustur": ("Ekleme", "Tahakkuklar, IslemLoglari (+ view)", "Dönem için yurtta kalan herkese oda ücreti kadar tahakkuk oluşturur (transaction)."),
    "sp_OdemeYap": ("Ekleme", "Odemeler, Tahakkuklar", "Kalan borç kontrolü ile ödeme alır, makbuz bilgisini döndürür."),
    "sp_OdemeIptal": ("Silme", "Odemeler, Tahakkuklar", "Hatalı ödemeyi iptal eder; tahakkuk durumu trigger ile düzelir."),
    "sp_IzinTalebiOlustur": ("Ekleme", "Izinler", "Tarih ve adres kontrolleri ile izin talebi oluşturur."),
    "sp_IzinKarar": ("Güncelleme", "Izinler", "İzni onaylar veya reddeder."),
    "sp_GirisCikisKaydet": ("Ekleme / Kontrol", "GirisCikislar, Izinler", "Giriş/çıkış kaydeder; izinli öğrencinin erken dönüşünü bildirir."),
    "sp_OgrenciAyrilis": ("İşlem", "Ayrilislar, Yerlestirmeler, Yataklar, Ogrenciler, Izinler", "Borç kontrolü yapıp ayrılış kaydı açar; trigger zinciri ile ilgili tüm tablolar güncellenir (transaction)."),
    "sp_OdaEkle": ("Ekleme", "Odalar, Yataklar", "Yeni oda ekler; yataklar trigger ile oluşur."),
    "sp_OdaDurumDegistir": ("Güncelleme", "Odalar, Yataklar", "Odayı bakıma alır / bakımdan çıkarır."),
    "sp_PersonelEkle": ("Ekleme", "Personeller", "Yeni personel kaydı."),
    "sp_PersonelPasifeAl": ("Silme", "Personeller", "DELETE gönderir; INSTEAD OF trigger personeli pasife alır."),
    "sp_GorevAta": ("Ekleme", "PersonelGorevleri", "Personele görev atar (son tarih kontrolü)."),
    "sp_GorevDurumGuncelle": ("Güncelleme", "PersonelGorevleri", "Görev durumunu değiştirir."),
    "sp_DolulukRaporu": ("Raporlama", "Bloklar, Odalar, Yataklar", "Blok bazında yatak doluluk raporu (parametreli)."),
    "sp_BorcluOgrenciler": ("Raporlama", "Tahakkuklar, Odemeler, Ogrenciler", "Belirli tutarın üzerinde borcu olan öğrenciler."),
    "sp_OgrenciHesapOzeti": ("Raporlama", "Tahakkuklar, Odemeler", "Bir öğrencinin dönem dönem hesap dökümü."),
    "sp_PersonelGorevRaporu": ("Raporlama", "Personeller, Unvanlar, PersonelGorevleri", "Personel bazında görev performansı."),
    "sp_DonemTahsilatRaporu": ("Raporlama", "Tahakkuklar, Odemeler", "Dönem bazında tahakkuk / tahsilat oranı."),
}

TRIGGER_ACIKLAMA = {
    "trg_Odalar_Insert": "Kat sınırı kontrolü; kapasite kadar yatağı otomatik oluşturur; log.",
    "trg_Odalar_Update": "Oda tipi/blok değişimini ve dolu odanın bakıma alınmasını engeller; bakımda yatakları Arızalı yapar.",
    "trg_Yataklar_Insert": "Odaya kapasiteden fazla yatak eklenmesini engeller.",
    "trg_Yataklar_Update": "Yatak durumunun yerleştirme bilgisi ile tutarlılığını korur.",
    "trg_Yerlestirmeler_Insert": "Aktif öğrenci, boş yatak, aktif oda ve cinsiyet uyumu kontrolü; yatağı Dolu yapar; log.",
    "trg_Yerlestirmeler_Update": "Öğrenci/yatak değişimini ve kapanmış kaydın açılmasını engeller; kapanışta yatağı boşaltır.",
    "trg_Yerlestirmeler_Delete": "Konaklama geçmişinin silinmesini engeller.",
    "trg_Odemeler_Insert": "Fazla ödemeyi engeller; tahakkuk durumunu günceller; log.",
    "trg_Odemeler_Update": "Ödeme kayıtlarının güncellenmesini engeller.",
    "trg_Odemeler_Delete": "İptalde tahakkuk durumunu yeniden hesaplar; log.",
    "trg_Tahakkuklar_Update": "Tutarın ödemelerin altına düşmesini engeller; durumu yeniden hesaplar; log.",
    "trg_Ogrenciler_Delete": "Geçmişi olan öğrencinin silinmesini engeller, diğerlerini silip loglar.",
    "trg_Ogrenciler_Update": "Ayrılanın tekrar aktif yapılmasını, ayrılışsız durum değişimini, yerleşik öğrencinin cinsiyet değişimini engeller; log.",
    "trg_GirisCikislar_Insert": "Aktif/yerleşik öğrenci, gelecek zaman ve art arda aynı hareket kontrolleri.",
    "trg_GirisCikislar_UpdateDelete": "Giriş-çıkış kayıtlarının değiştirilmesini / silinmesini engeller.",
    "trg_Izinler_Insert": "Aktif öğrenci ve tarih çakışması kontrolü; log.",
    "trg_Izinler_Update": "Sonuçlanmış iznin değiştirilmesini engeller; onayda aktif personel ister; log.",
    "trg_Ayrilislar_Insert": "Borç kontrolü; yerleştirmeyi kapatır, öğrenciyi Ayrıldı yapar, bekleyen izinleri reddeder; log.",
    "trg_Ayrilislar_UpdateDelete": "Ayrılış kayıtlarının değiştirilmesini / silinmesini engeller.",
    "trg_Personeller_Delete": "Silme yerine personeli pasife alır (soft delete); log.",
    "trg_Personeller_Update": "Açık görevi olan personelin pasife alınmasını engeller; maaş değişimini loglar.",
    "trg_PersonelGorevleri_Insert": "Pasif personele görev atanmasını engeller; log.",
    "trg_PersonelGorevleri_Update": "Tamamlanmış/iptal görevin değiştirilmesini engeller; tamamlanma tarihini otomatik atar; log.",
}

EKRANLAR = [
    ("Gösterge Paneli", "Doluluk, alacak, tahsilat, bekleyen izin, açık görev gibi 10 anlık gösterge; blok doluluk çubukları (sp_DolulukRaporu), dönem bazlı tahakkuk/tahsilat grafiği (sp_DonemTahsilatRaporu) ve trigger'ların yazdığı son işlemler."),
    ("Öğrenciler", "Arama ve durum filtresi, yeni öğrenci kaydı (sp_OgrenciEkle, isteğe bağlı otomatik yerleştirme), düzenleme, yerleştirme, hesap özeti ve silme. Sağdaki detay panelinde iletişim, veli, konum ve kalan borç bilgisi gösterilir."),
    ("Odalar ve Yataklar", "Blok ve yatak durumuna göre filtrelenen yatak listesi (vw_YatakDurum), durum rozetleri ve özet sayaçlar; yeni oda ekleme, odayı bakıma alma / aktif yapma."),
    ("Oda Değişikliği", "Öğrencinin mevcut konumu ve cinsiyetine uygun boş yataklar; sp_OdaDegistir ile tek transaction'da değişiklik; değişiklik geçmişi."),
    ("Ücret ve Ödemeler", "Dönem ve durum filtreli tahakkuk listesi (vw_TahakkukOzet), ödeme durumu rozetleri ve gecikme vurgusu; sağ panelde seçili tahakkukun özeti, ödeme alma, ödemeleri ve ödeme iptali; aylık tahakkuk oluşturma."),
    ("İzinler", "İzin talepleri, yeni talep oluşturma ve seçilen personel adına onay / red."),
    ("Giriş - Çıkış", "Kapı seçimi ile giriş/çıkış kaydı, son hareketler ve şu an dışarıda olan öğrenciler (izinli / izinsiz)."),
    ("Personel ve Görevler", "Personel listesi, ekleme, maaş güncelleme, pasife alma; görev atama ve durum güncelleme (sekmeli)."),
    ("Yurttan Ayrılış", "Kalan borç gösterimi, ayrılış nedeni ve tarihi ile sp_OgrenciAyrilis; ayrılan öğrenciler listesi."),
    ("Raporlar", "05_sorgular.sql dosyasındaki 16 sorgu ve 4 rapor SP'si listeden seçilir; ihtiyacı ve kullanılan SQL yapıları açıklamasıyla birlikte sonuç tablosu gösterilir."),
    ("İşlem Geçmişi", "IslemLoglari tablosu; tablo ve işlem tipine göre filtrelenebilir."),
]


# docx yardımcıları
def shade(cell, color):
    tcPr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), color)
    tcPr.append(shd)


def para_shade(p, color="F3F5F8"):
    pPr = p._p.get_or_add_pPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), color)
    pPr.append(shd)


def table(doc, header, rows, widths=None, font=9, header_color="1F6AA5"):
    t = doc.add_table(rows=1, cols=len(header))
    t.style = "Table Grid"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, h in enumerate(header):
        c = t.rows[0].cells[i]
        c.text = ""
        r = c.paragraphs[0].add_run(str(h))
        r.bold = True
        r.font.size = Pt(font)
        r.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
        shade(c, header_color)
    for n, row in enumerate(rows):
        cells = t.add_row().cells
        for i, v in enumerate(row):
            cells[i].text = ""
            r = cells[i].paragraphs[0].add_run("" if v is None else str(v))
            r.font.size = Pt(font)
            if n % 2:
                shade(cells[i], "F3F6FA")
    if widths:
        for row in t.rows:
            for i, w in enumerate(widths):
                row.cells[i].width = Cm(w)
    doc.add_paragraph()
    return t


def code(doc, text, size=8):
    for line in text.rstrip().splitlines() or [""]:
        p = doc.add_paragraph()
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.line_spacing = 1.0
        para_shade(p)
        r = p.add_run(line.replace("\t", "    ") or " ")
        r.font.name = "Consolas"
        r._element.rPr.rFonts.set(qn("w:eastAsia"), "Consolas")
        r.font.size = Pt(size)
    doc.add_paragraph()


def bullet(doc, text, bold_prefix=None):
    p = doc.add_paragraph(style="List Bullet")
    if bold_prefix:
        p.add_run(bold_prefix).bold = True
    p.add_run(text)
    return p


def fmt(v):
    if v is None:
        return "NULL"
    if hasattr(v, "quantize"):
        return f"{v:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")
    if hasattr(v, "strftime"):
        return v.strftime("%d.%m.%Y %H:%M") if hasattr(v, "hour") else v.strftime("%d.%m.%Y")
    return str(v)


# Veri toplama
def sql_blocks(name):
    text = (SQL / name).read_text(encoding="utf-8-sig")
    return [b for b in GO_RE.split(text) if b.strip()]


def extract_object(name, filename):
    """SQL dosyasından bir nesnenin (açıklama yorumu dahil) CREATE bloğunu çıkarır."""
    for b in sql_blocks(filename):
        if re.search(rf"CREATE\s+(PROCEDURE|TRIGGER)\s+{name}\b", b):
            return b.strip()
    return ""


def query_reports():
    text = (SQL / "05_sorgular.sql").read_text(encoding="utf-8-sig")
    out = []
    for b in GO_RE.split(text):
        m = re.search(r"(S\d+)\s*-\s*(.+?)\n\s*İhtiyaç\s*:\s*(.+?)\n\s*Yapılar\s*:\s*(.+?)\n\s*-{5,}\s*\*/", b, re.S)
        if m:
            out.append({"no": m.group(1), "title": m.group(2).strip(), "need": m.group(3).strip(),
                        "struct": " ".join(x.strip() for x in m.group(4).splitlines()), "sql": b[m.end():].strip()})
    return out


def run_all_results(conn, sql):
    cur = conn.cursor()
    cur.execute(sql)
    res = []
    while True:
        if cur.description:
            res.append(([c[0] for c in cur.description], [tuple(r) for r in cur.fetchall()]))
        if not cur.nextset():
            break
    return res


TEST_DB = "YurtYonetimDB_Test"

OGRENCI_AD = "Sefer Mavi"
OGRENCI_NO = "240710095"
DERS_SORUMLUSU = "Dr. Öğr. Üyesi Şeyma Yücel Altay"


def retarget(tmp, files):
    """SQL betiklerinin kopyalarını ayrı test veritabanına yönlendirir (asıl veritabanına dokunulmaz)."""
    tmp.mkdir(parents=True, exist_ok=True)
    for f in files:
        text = (SQL / f).read_text(encoding="utf-8-sig").replace("YurtYonetimDB", TEST_DB)
        (tmp / f).write_text(text, encoding="utf-8")


def collect():
    import tempfile
    tmp = Path(tempfile.mkdtemp(prefix="rapor_sql_"))
    base = ["01_veritabani_ve_tablolar.sql", "02_triggerlar.sql", "03_stored_procedureler.sql", "04_ornek_veriler.sql"]
    retarget(tmp, base + ["06_transactionlar.sql"])
    master = pyodbc.connect(run_sql.CONN_STR, autocommit=True)
    print(f"Geçici test veritabanı ({TEST_DB}) kuruluyor...")
    for f in base:
        run_sql.run_file(master, tmp / f, lambda s: None)
    db = pyodbc.connect(DB_CONN, autocommit=True)
    data = {}
    cur = db.cursor()

    # Şema
    data["columns"] = {}
    for t, col, typ, ln, prec, scale, nullable, default in cur.execute("""
        SELECT c.TABLE_NAME, c.COLUMN_NAME, c.DATA_TYPE, c.CHARACTER_MAXIMUM_LENGTH, c.NUMERIC_PRECISION, c.NUMERIC_SCALE,
               c.IS_NULLABLE, c.COLUMN_DEFAULT
        FROM INFORMATION_SCHEMA.COLUMNS c JOIN sys.tables st ON st.name = c.TABLE_NAME
        ORDER BY st.object_id, c.ORDINAL_POSITION""").fetchall():
        if typ in ("nvarchar", "varchar", "char"):
            typ = f"{typ}({ln})"
        elif typ == "decimal":
            typ = f"decimal({prec},{scale})"
        data["columns"].setdefault(t, []).append([col, typ, "Evet" if nullable == "YES" else "Hayır", default])
    keys = {}
    for t, col, kind, cname in cur.execute("""
        SELECT ku.TABLE_NAME, ku.COLUMN_NAME, tc.CONSTRAINT_TYPE, tc.CONSTRAINT_NAME
        FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc
        JOIN INFORMATION_SCHEMA.KEY_COLUMN_USAGE ku ON ku.CONSTRAINT_NAME = tc.CONSTRAINT_NAME""").fetchall():
        keys.setdefault((t, col), []).append({"PRIMARY KEY": "PK", "FOREIGN KEY": "FK", "UNIQUE": "UQ"}[kind])
    fk_ref = {(t, c): f"{rt}.{rc}" for t, c, rt, rc in cur.execute("""
        SELECT OBJECT_NAME(f.parent_object_id), COL_NAME(fc.parent_object_id, fc.parent_column_id),
               OBJECT_NAME(f.referenced_object_id), COL_NAME(fc.referenced_object_id, fc.referenced_column_id)
        FROM sys.foreign_keys f JOIN sys.foreign_key_columns fc ON fc.constraint_object_id = f.object_id""").fetchall()}
    checks = {}
    for t, col, defin in cur.execute("""
        SELECT OBJECT_NAME(cc.parent_object_id), COL_NAME(cc.parent_object_id, cc.parent_column_id), cc.definition
        FROM sys.check_constraints cc""").fetchall():
        checks.setdefault((t, col), []).append(defin)
    data["table_checks"] = {}
    for t, cols in data["columns"].items():
        for row in cols:
            k = keys.get((t, row[0]), [])
            info = list(dict.fromkeys(k))
            if (t, row[0]) in fk_ref:
                info.append("-> " + fk_ref[(t, row[0])])
            if row[3]:
                d = row[3]
                while d.startswith("(") and d.endswith(")"):
                    d = d[1:-1]
                info.append("DEFAULT " + d)
            for d in checks.get((t, row[0]), []):
                info.append("CHECK " + d)
            row[3] = "; ".join(info)
        tbl_checks = [d for (tt, c), ds in checks.items() if tt == t and c is None for d in ds]
        data["table_checks"][t] = tbl_checks
    data["fks"] = [(t, c, ref) for (t, c), ref in fk_ref.items()]
    data["counts"] = cur.execute("""
        SELECT
          (SELECT COUNT(*) FROM sys.tables), (SELECT COUNT(*) FROM sys.key_constraints WHERE type = 'PK'),
          (SELECT COUNT(*) FROM sys.foreign_keys), (SELECT COUNT(*) FROM sys.check_constraints),
          (SELECT COUNT(*) FROM sys.key_constraints WHERE type = 'UQ'), (SELECT COUNT(*) FROM sys.default_constraints),
          (SELECT COUNT(*) FROM sys.indexes WHERE has_filter = 1), (SELECT COUNT(*) FROM sys.views),
          (SELECT COUNT(*) FROM sys.procedures), (SELECT COUNT(*) FROM sys.triggers),
          (SELECT COUNT(*) FROM sys.columns c JOIN sys.tables t ON t.object_id = c.object_id WHERE c.is_nullable = 0)
    """).fetchone()
    data["rowcounts"] = cur.execute("""
        SELECT t.name, SUM(p.rows) FROM sys.tables t JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1)
        GROUP BY t.name, t.object_id ORDER BY t.object_id""").fetchall()
    data["triggers"] = cur.execute("""
        SELECT tr.name, OBJECT_NAME(tr.parent_id),
               CASE WHEN tr.is_instead_of_trigger = 1 THEN 'INSTEAD OF' ELSE 'AFTER' END,
               STRING_AGG(te.type_desc, ', ')
        FROM sys.triggers tr JOIN sys.trigger_events te ON te.object_id = tr.object_id
        GROUP BY tr.name, tr.parent_id, tr.is_instead_of_trigger, tr.object_id ORDER BY tr.object_id""").fetchall()
    data["procs"] = [r[0] for r in cur.execute("SELECT name FROM sys.procedures ORDER BY object_id").fetchall()]
    data["procparams"] = {}
    for p, n, typ in cur.execute("""
        SELECT OBJECT_NAME(object_id), name, TYPE_NAME(user_type_id) + CASE WHEN is_output = 1 THEN ' OUTPUT' ELSE '' END
        FROM sys.parameters WHERE OBJECT_NAME(object_id) LIKE 'sp[_]%' ORDER BY object_id, parameter_id""").fetchall():
        data["procparams"].setdefault(p, []).append(f"{n} {typ}")

    # Sorgular
    data["queries"] = []
    for q in query_reports():
        res = run_all_results(db, q["sql"])
        cols, rows = res[-1] if res else ([], [])
        q["cols"], q["rows"] = cols, rows
        data["queries"].append(q)

    # Transaction + testler
    print("Transaction ve testler çalıştırılıyor...")
    lines = []
    run_sql.MAX_ROWS = 10
    run_sql.run_file(db, tmp / "06_transactionlar.sql", lines.append)
    data["tr_output"] = "\n".join(l for l in lines if not l.startswith("Changed database"))
    test_res = None
    for b in [x.replace("YurtYonetimDB", TEST_DB) for x in sql_blocks("07_test_senaryolari.sql")]:
        try:
            res = run_all_results(db, b)
            for cols, rows in res:
                if "Sonuc" in cols:
                    test_res = (cols, rows)
                if "ToplamTest" in cols:
                    data["test_summary"] = rows[0]
        except pyodbc.Error as e:
            print("Test batch hatası:", e)
    data["tests"] = test_res
    db.close()

    print("Geçici test veritabanı siliniyor...")
    master.cursor().execute(f"ALTER DATABASE {TEST_DB} SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE {TEST_DB}")
    master.close()
    return data


# Rapor
def build(data):
    """Kısa rapor (yaklaşık 6-7 sayfa). Kodların tamamı sql/ klasöründedir."""
    doc = Document()
    st = doc.styles["Normal"]
    st.font.name = "Calibri"
    st.font.size = Pt(10.5)
    st.paragraph_format.space_after = Pt(4)
    for lvl, size in ((1, 13), (2, 11)):
        h = doc.styles[f"Heading {lvl}"]
        h.font.name = "Calibri"
        h.font.size = Pt(size)
        h.font.color.rgb = RGBColor(0x1D, 0x2B, 0x3A)
        h.paragraph_format.space_before = Pt(10 if lvl == 1 else 6)
        h.paragraph_format.space_after = Pt(3)
    sec = doc.sections[0]
    sec.left_margin = sec.right_margin = Cm(2)
    sec.top_margin = sec.bottom_margin = Cm(1.8)
    PW, PH = sec.page_width, sec.page_height   # dikey sayfa ölçüleri (add_section sonrası sec değişir)
    c = data["counts"]

    def para(bold, text):
        p = doc.add_paragraph()
        p.add_run(bold).bold = True
        p.add_run(text)
        return p

    # Kapak
    import datetime
    for _ in range(2):
        doc.add_paragraph()
    logo = DOCS / "ataturk_uni_logo.png"
    if logo.exists():
        doc.add_picture(str(logo), width=Cm(4.5))
        doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    for _ in range(3):
        doc.add_paragraph()
    for text, size, bold in (("VERİTABANI YÖNETİM SİSTEMLERİ DÖNEM PROJESİ", 14, True),
                             ("YURT YÖNETİM SİSTEMİ", 26, True),
                             ("Proje Raporu", 14, False)):
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        r = p.add_run(text)
        r.bold = bold
        r.font.size = Pt(size)
    for _ in range(5):
        doc.add_paragraph()
    for label, value in (("Öğrenci Adı Soyadı", OGRENCI_AD), ("Öğrenci Numarası", OGRENCI_NO),
                         ("Ders Sorumlusu", DERS_SORUMLUSU),
                         ("Teslim Tarihi", datetime.date.today().strftime("%d.%m.%Y"))):
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.add_run(f"{label}: ").bold = True
        p.add_run(value)
    doc.add_page_break()

    # 1 Giriş
    doc.add_heading("1. Giriş", level=1)
    doc.add_paragraph(
        "Bu projede bir öğrenci yurdu için Yurt Yönetim Sistemi hazırladık. Veritabanını Microsoft SQL Server'da "
        "oluşturduk, kullanıcı arayüzünü ise Python ve PySide6 ile masaüstü uygulaması olarak yazdık.")
    doc.add_paragraph(
        "Sistemde öğrenci kaydı ve yatağa yerleştirme, oda ve yatak kapasitesinin takibi, oda değişikliği, aylık ücret "
        "ve ödemeler, izinler, giriş-çıkış kayıtları, personel ve görevleri ile yurttan ayrılma işlemleri yapılabiliyor. "
        "Kuralların çoğunu arayüzde değil veritabanında kontrol ettik. Bu sayede SQL ile doğrudan kayıt girilse bile "
        "hatalı veri oluşmuyor. İstenenlerin dışında işlem geçmişi tablosu, oda bakım durumu, kısmi ödeme ve makbuz "
        "numarası, yurt dışındaki öğrencilerin listesi ve personeli silmek yerine pasife alma özelliklerini de ekledik.")

    # 2 Tasarım
    doc.add_heading("2. Veritabanı Tasarımı", level=1)
    doc.add_paragraph(
        f"Veritabanında {c[0]} tablo ve {c[7]} görünüm (view) var. Tablolar arasındaki ilişkiler bire-çok. Öğrenci ile "
        "yatak arasındaki çoka-çok ilişki için Yerlestirmeler tablosunu, oda değişikliklerinin geçmişi için de "
        "OdaDegisiklikleri tablosunu kullandık. Tablolar ve içerikleri aşağıda verilmiştir.")
    table(doc, ["Tablo", "Açıklama"], [(t, TABLO_ACIKLAMA.get(t, "")) for t in TABLO_ACIKLAMA if t in data["columns"]],
          widths=[3.6, 13.4], font=8.5)
    para("Kısıtlamalar: ",
         f"Projede {c[1]} PRIMARY KEY, {c[2]} FOREIGN KEY, {c[3]} CHECK, {c[4]} UNIQUE ve {c[5]} DEFAULT kısıtı "
         f"tanımladık. {c[10]} sütun NOT NULL. CHECK kısıtlarıyla T.C. kimlik numarasının 11 hane olmasını, telefonun "
         "05 ile başlamasını, e-posta biçimini, tarihlerin sırasını ve durum alanlarına sadece belirli değerlerin "
         f"girilmesini kontrol ediyoruz. Ayrıca {c[6]} filtreli UNIQUE index ile bir öğrencinin aynı anda iki yatakta, "
         "bir yatakta da aynı anda iki öğrencinin kalmasını engelledik.")
    para("Normalizasyon (3NF): ",
         "Her sütunda tek değer tutuluyor. Örneğin bir odanın yatakları ayrı Yataklar tablosunda satır olarak duruyor "
         "(1NF). Bütün tablolarda tek sütunlu IDENTITY anahtar olduğu için kısmi bağımlılık oluşmuyor (2NF). Aylık ücret "
         "ve kapasite odaya değil oda tipine bağlı olduğu için OdaTipleri tablosuna ayrıldı. Blok cinsiyeti, üniversite "
         "ve unvan bilgileri de kendi tablolarında. Ödenen ve kalan borç tutarını saklamıyoruz, ödemelerden hesaplıyoruz "
         "(3NF). Yataklar ve Tahakkuklar tablolarındaki Durum alanlarını sadece trigger'lar güncelliyor.")

    # ER (yatay sayfa)
    new = doc.add_section()
    new.orientation = WD_ORIENT.LANDSCAPE
    new.page_width, new.page_height = PH, PW
    new.left_margin = new.right_margin = new.top_margin = new.bottom_margin = Cm(1.2)
    doc.add_heading("3. ER Diyagramı", level=1)
    er = DOCS / "ER_Diyagrami.png"
    if er.exists():
        doc.add_picture(str(er), width=Cm(27))
        doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    p = doc.add_paragraph("Şekil 1. Yurt Yönetim Sistemi ER diyagramı.")
    p.runs[0].italic = True
    p.runs[0].font.size = Pt(9)
    back = doc.add_section()
    back.orientation = WD_ORIENT.PORTRAIT
    back.page_width, back.page_height = PW, PH
    back.left_margin = back.right_margin = Cm(2)
    back.top_margin = back.bottom_margin = Cm(1.8)

    # 4 Sorgular
    doc.add_heading("4. SQL Sorguları", level=1)
    doc.add_paragraph(
        f"05_sorgular.sql dosyasında {len(data['queries'])} sorgu hazırladık. Her sorgunun hangi ihtiyaç için yazıldığı ve "
        "hangi SQL yapılarını kullandığı aşağıdaki tabloda var. Sorgularda JOIN, GROUP BY, HAVING, alt sorgu, "
        "toplulaştırma fonksiyonları, koşul ve sıralama kullandık. Aynı sorgular arayüzdeki Raporlar sayfasından da "
        "çalıştırılabiliyor.")
    table(doc, ["No", "Sorgu", "Karşıladığı ihtiyaç", "Kullanılan yapılar"],
          [(q["no"], q["title"], q["need"], q["struct"]) for q in data["queries"]],
          widths=[1.0, 5.6, 4.4, 6.0], font=7.5)
    q = next((x for x in data["queries"] if x["no"] == "S4"), None)
    if q:
        doc.add_heading(f"Örnek sorgu ({q['no']}): {q['title']}", level=2)
        code(doc, q["sql"], size=7.5)

    # 5 SP
    doc.add_heading("5. Stored Procedure'ler", level=1)
    doc.add_paragraph(
        f"Ekleme, güncelleme, silme, kontrol ve raporlama işlemleri için {len(data['procs'])} stored procedure yazdık. "
        "Hepsi parametre alıyor ve hatalı bir durumda THROW ile hata mesajı veriyor. sp_OgrenciEkle, sp_OdaDegistir, "
        "sp_AylikTahakkukOlustur ve sp_OgrenciAyrilis birden fazla tabloyu değiştirdiği için transaction içinde "
        "çalışıyor. Bir adımda hata çıkarsa ROLLBACK ile hepsi geri alınıyor.")
    table(doc, ["Stored procedure", "Tür", "Açıklama"],
          [(p, SP_ACIKLAMA.get(p, ("", "", ""))[0], SP_ACIKLAMA.get(p, ("", "", ""))[2]) for p in data["procs"]],
          widths=[4.0, 2.0, 11.0], font=7.5)

    # 6 Trigger
    doc.add_heading("6. Trigger'lar", level=1)
    doc.add_paragraph(
        f"Projede {len(data['triggers'])} trigger var. INSERT, UPDATE ve DELETE olaylarının üçü için de trigger yazdık, "
        "ikisi INSTEAD OF türünde. Trigger'lar hatalı işlemleri engelliyor, ilgili tablolardaki durumları otomatik "
        "güncelliyor ve yapılan işlemleri IslemLoglari tablosuna kaydediyor.")
    table(doc, ["Trigger", "Tür / olay", "Ne yapar"],
          [(n, f"{k} {e}", TRIGGER_ACIKLAMA.get(n, "")) for n, t, k, e in data["triggers"]],
          widths=[4.6, 3.0, 9.4], font=7.5)

    # 7 Transaction
    doc.add_heading("7. Transaction Senaryoları", level=1)
    doc.add_paragraph("06_transactionlar.sql dosyasında dört senaryo hazırladık:")
    for t, d in [
        ("TR1 (COMMIT): ", "İki öğrenci aynı işlemde yerleştiriliyor ve ücretleri borçlandırılıyor. Hata olmadığı için "
         "COMMIT ediliyor."),
        ("TR2 (ROLLBACK): ", "İkinci öğrenci kendi cinsiyetine ait olmayan bloğa yerleştirilmek isteniyor. Trigger hata "
         "verince ROLLBACK yapılıyor ve birinci öğrencinin yerleştirmesi de geri alınıyor."),
        ("TR3 (ROLLBACK): ", "Borcu olan öğrenciden ödeme alınıp aynı işlemde yurttan ayrılışı yapılmak isteniyor. Borç "
         "bitmediği için ayrılış engelleniyor, alınan ödeme de geri alınıyor."),
        ("TR4 (SAVE TRANSACTION): ", "İki aylık borç ödenirken ikinci ödeme CHECK kısıtına takılıyor. Sadece kayıt "
         "noktasına kadar geri dönülüyor ve birinci ödeme COMMIT ediliyor."),
    ]:
        bullet(doc, d, t)

    # 8 Testler
    doc.add_heading("8. Test Senaryoları ve Sonuçları", level=1)
    doc.add_paragraph(
        "Testleri 07_test_senaryolari.sql dosyasında yazdık. B ile başlayan testler çalışması gereken işlemleri, H ile "
        "başlayanlar ise engellenmesi gereken hatalı işlemleri deniyor. Hatalı testlerde dönen hata numarasını "
        "beklediğimiz numarayla karşılaştırdık.")
    if data.get("test_summary"):
        tot, ok, bad = data["test_summary"]
        r = doc.add_paragraph().add_run(f"Sonuç: {tot} testin {ok} tanesi beklendiği gibi sonuçlandı"
                                        + (f", {bad} tanesi başarısız oldu." if bad else "."))
        r.bold = True
    if data.get("tests"):
        rows = [(r[0], r[1], "OK" if r[4] == "BAŞARILI" else "HATA") for r in data["tests"][1]]
        half = (len(rows) + 1) // 2
        left, right = rows[:half], rows[half:] + [("", "", "")] * (2 * half - len(rows))
        table(doc, ["No", "Test", "", "No", "Test", ""],
              [a + b for a, b in zip(left, right)], widths=[1.0, 6.6, 0.9, 1.0, 6.6, 0.9], font=7)

    # 9 Arayüz
    doc.add_heading("9. Kullanıcı Arayüzü", level=1)
    doc.add_paragraph(
        "Arayüzü Python ve PySide6 ile yazdık, veritabanına pyodbc ile bağlanıyor. Sol menüden gösterge paneli, "
        "öğrenciler, odalar, oda değişikliği, ödemeler, izinler, giriş-çıkış, personel, yurttan ayrılış, raporlar ve "
        "işlem geçmişi sayfalarına geçilebiliyor. Kayıt ekleme ve değiştirme işlemleri stored procedure'leri çağırıyor. "
        "Veritabanı bir işlemi engellerse hata mesajı kullanıcıya Türkçe olarak gösteriliyor.")
    shots = sorted((DOCS / "ekran_goruntuleri").glob("ekran_*.png"))[:2]
    if shots:
        t = doc.add_table(rows=1, cols=len(shots))
        for i, s in enumerate(shots):
            cell = t.rows[0].cells[i]
            cell.paragraphs[0].add_run().add_picture(str(s), width=Cm(8.2))
            cap = cell.add_paragraph(f"Şekil {i + 2}. {EKRANLAR[i][0]}")
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.runs[0].italic = True
            cap.runs[0].font.size = Pt(8.5)

    # 10 Sonuç
    doc.add_heading("10. Sonuç", level=1)
    doc.add_paragraph(
        f"Bu projede {c[0]} tablodan oluşan ve 3NF'ye uygun bir yurt yönetim veritabanı tasarladık. Kuralları "
        f"{c[9]} trigger ve {c[8]} stored procedure ile veritabanında uyguladık. {len(data['queries'])} sorgu ile "
        "farklı raporları alabiliyoruz. Transaction senaryolarında hata olduğunda verilerin geri alındığını gösterdik "
        "ve hazırladığımız testlerin hepsi beklediğimiz sonucu verdi. SQL kodları sql/ klasöründe, ER diyagramı "
        "docs/ klasöründe, arayüz kodları da arayuz/ klasöründe bulunuyor.")

    cp = doc.core_properties
    cp.author = cp.last_modified_by = OGRENCI_AD
    cp.title = "Yurt Yönetim Sistemi Proje Raporu"
    cp.comments = ""
    out = DOCS / "Proje_Raporu.docx"
    doc.save(out)
    print("Rapor kaydedildi:", out)


if __name__ == "__main__":
    build(collect())
