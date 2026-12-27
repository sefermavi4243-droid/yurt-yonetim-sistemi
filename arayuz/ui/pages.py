import datetime as dt
import re
from pathlib import Path

from PySide6.QtCore import Qt, QTimer
from PySide6.QtWidgets import (QFrame, QGridLayout, QHBoxLayout, QLabel, QLineEdit, QListWidget, QListWidgetItem,
                               QScrollArea, QTabWidget, QVBoxLayout, QWidget)

from db import Database, DBError

from . import theme as T
from .widgets import (Badge, BarChart, Card, Combo, DataTable, DateEdit, FormDialog, KpiCard, OccupancyBars,
                      SearchBox, StatPill, ask, button, fmt, hline, id_of, label, money, parse_date, parse_money)

SQL_DIR = Path(__file__).resolve().parent.parent.parent / "sql"


# Temel sayfa
class Page(QWidget):
    title = ""
    subtitle = ""

    def __init__(self, app):
        super().__init__()
        self.app = app
        self.db: Database = app.db
        outer = QVBoxLayout(self)
        outer.setContentsMargins(32, 26, 32, 26)
        outer.setSpacing(18)
        head = QHBoxLayout()
        col = QVBoxLayout()
        col.setSpacing(2)
        col.addWidget(label(self.title, "pageTitle"))
        if self.subtitle:
            col.addWidget(label(self.subtitle, "pageSub"))
        head.addLayout(col)
        head.addStretch()
        self.actions = QHBoxLayout()
        self.actions.setSpacing(8)
        head.addLayout(self.actions)
        outer.addLayout(head)
        self.body = QVBoxLayout()
        self.body.setSpacing(16)
        outer.addLayout(self.body, 1)
        self.build()

    def build(self):
        pass

    def refresh(self):
        pass

    # -- yardımcılar
    def action(self, text, slot, kind="secondary", icon_name=None):
        b = button(text, slot, kind, icon_name)
        self.actions.addWidget(b)
        return b

    def filterbar(self, parent_layout=None):
        bar = QHBoxLayout()
        bar.setSpacing(10)
        (parent_layout or self.body).addLayout(bar)
        return bar

    def run(self, func, success=None):
        """DB işlemini çalıştırır; hatayı gösterir, başarıda bildirim verir ve sayfayı yeniler."""
        try:
            result = func()
        except DBError as e:
            self.app.message("İşlem reddedildi", str(e), "danger")
            return None
        except ValueError as e:
            self.app.message("Eksik / hatalı bilgi", str(e), "warning")
            return None
        if success:
            self.app.toast(success)
        self.refresh()
        return result

    def need(self, row, what):
        if not row:
            self.app.message("Seçim yapılmadı", f"Önce listeden bir {what} seçiniz.", "info")
            return False
        return True

    def debounce(self, slot, ms=250):
        t = QTimer(self, singleShot=True, interval=ms)
        t.timeout.connect(slot)
        return t

    # sık kullanılan listeler
    def active_students(self, placed=None, gender=None):
        sql = ("SELECT o.OgrenciID, o.Ad + ' ' + o.Soyad FROM Ogrenciler o "
               "LEFT JOIN Yerlestirmeler y ON y.OgrenciID = o.OgrenciID AND y.BitisTarihi IS NULL "
               "WHERE o.Durum = N'Aktif'")
        if placed is True:
            sql += " AND y.YerlestirmeID IS NOT NULL"
        elif placed is False:
            sql += " AND y.YerlestirmeID IS NULL"
        params = ()
        if gender:
            sql += " AND o.Cinsiyet = ?"
            params = (gender,)
        sql += " ORDER BY o.Ad, o.Soyad"
        return [f"{r[0]} - {r[1]}" for r in self.db.rows(sql, params)]

    def active_staff(self):
        return [f"{r[0]} - {r[1]} ({r[2]})" for r in self.db.rows(
            "SELECT p.PersonelID, p.Ad + ' ' + p.Soyad, u.UnvanAdi FROM Personeller p "
            "JOIN Unvanlar u ON u.UnvanID = p.UnvanID WHERE p.Aktif = 1 ORDER BY p.PersonelID")]

    def empty_beds(self, gender=None):
        sql = ("SELECT y.YatakID, b.BlokAdi + '-' + od.OdaNo + '/' + y.YatakNo, t.TipAdi, t.AylikUcret "
               "FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID JOIN Bloklar b ON b.BlokID = od.BlokID "
               "JOIN OdaTipleri t ON t.OdaTipID = od.OdaTipID WHERE y.Durum = N'Boş' AND od.Durum = N'Aktif'")
        params = ()
        if gender:
            sql += " AND b.Cinsiyet = ?"
            params = (gender,)
        sql += " ORDER BY b.BlokAdi, od.OdaNo, y.YatakNo"
        return [f"{r[0]} - {r[1]}  ({r[2]}, {fmt(r[3])} ₺)" for r in self.db.rows(sql, params)]


def money0(v):
    """Kuruşsuz tutar: 122.000 ₺"""
    return f"{int(v or 0):,} ₺".replace(",", ".")


def form_card(title, subtitle=None, width=380):
    c = Card(title, subtitle)
    c.setFixedWidth(width)
    return c


def field(card, text, widget):
    card.lay.addSpacing(2)
    card.lay.addWidget(label(text, "fieldLabel"))
    card.lay.addWidget(widget)
    return widget


class InfoBox(QFrame):
    """Anahtar-değer satırlarından oluşan gri bilgi kutusu."""

    def __init__(self, keys):
        super().__init__()
        self.setObjectName("infoBox")
        g = QGridLayout(self)
        g.setContentsMargins(14, 10, 14, 10)
        g.setVerticalSpacing(6)
        self.vals = {}
        for i, k in enumerate(keys):
            g.addWidget(label(k, "detailKey"), i, 0)
            v = label("-", "detailVal")
            v.setAlignment(Qt.AlignRight | Qt.AlignVCenter)
            g.addWidget(v, i, 1)
            self.vals[k] = v

    def set(self, key, text, color=None):
        self.vals[key].setText(text)
        self.vals[key].setStyleSheet(f"color:{color};" if color else "")


# 1) Gösterge paneli
class DashboardPage(Page):
    title = "Gösterge Paneli"
    subtitle = "Yurdun anlık durumu"

    def build(self):
        self.action("Yenile", self.refresh, "secondary", "refresh")
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFrameShape(QFrame.NoFrame)
        scroll.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        inner = QWidget()
        lay = QVBoxLayout(inner)
        lay.setContentsMargins(0, 0, 4, 0)
        lay.setSpacing(16)
        scroll.setWidget(inner)
        self.body.addWidget(scroll)

        grid = QGridLayout()
        grid.setSpacing(14)
        specs = [("ogr", "Yurtta Kalan", "users", "info"), ("dol", "Doluluk", "bed", "violet"),
                 ("bos", "Boş Yatak", "bed", "success"), ("bek", "Bekleme Listesi", "clock", "warning"),
                 ("dis", "Şu An Dışarıda", "door", "gray"),
                 ("alc", "Toplam Alacak", "wallet", "danger"), ("tah", "Bu Ay Tahsilat", "money", "success"),
                 ("gec", "Gecikmiş Tahakkuk", "alert", "danger"), ("izn", "Bekleyen İzin", "calendar", "warning"),
                 ("gor", "Açık Görev", "briefcase", "info")]
        self.kpi = {}
        for i, (k, t, ic, kind) in enumerate(specs):
            c = KpiCard(t, ic, kind)
            grid.addWidget(c, i // 5, i % 5)
            self.kpi[k] = c
        lay.addLayout(grid)

        row = QHBoxLayout()
        row.setSpacing(16)
        occ = Card("Blok Doluluk Durumu", "Yatak kapasitesine göre")
        self.occ = OccupancyBars()
        occ.lay.addWidget(self.occ)
        occ.lay.addStretch()
        row.addWidget(occ, 1)
        ch = Card("Dönem Bazlı Tahsilat", "Tahakkuk edilen ve tahsil edilen tutarlar")
        self.chart = BarChart()
        ch.lay.addWidget(self.chart, 1)
        row.addWidget(ch, 1)
        lay.addLayout(row)

        self.log = DataTable("Son İşlemler", "Trigger'ların tuttuğu işlem geçmişinden")
        self.log.setMinimumHeight(330)
        lay.addWidget(self.log)

    def refresh(self):
        q = self.db.scalar
        dolu = q("SELECT COUNT(*) FROM Yataklar WHERE Durum = N'Dolu'")
        top = q("SELECT COUNT(*) FROM Yataklar")
        self.kpi["ogr"].set(q("SELECT COUNT(*) FROM vw_AktifYerlesimler"), "aktif yerleşim")
        self.kpi["dol"].set(f"%{100 * dolu / top:.0f}", f"{dolu} / {top} yatak dolu")
        self.kpi["bos"].set(q("SELECT COUNT(*) FROM Yataklar y JOIN Odalar o ON o.OdaID = y.OdaID "
                              "WHERE y.Durum = N'Boş' AND o.Durum = N'Aktif'"), "kullanıma hazır")
        self.kpi["bek"].set(q("SELECT COUNT(*) FROM Ogrenciler o WHERE o.Durum = N'Aktif' AND NOT EXISTS "
                              "(SELECT 1 FROM Yerlestirmeler y WHERE y.OgrenciID = o.OgrenciID AND y.BitisTarihi IS NULL)"),
                            "yerleştirilmeyi bekliyor")
        self.kpi["alc"].set(money0(q("SELECT ISNULL(SUM(Kalan), 0) FROM vw_TahakkukOzet")), "ödenmemiş toplam")
        self.kpi["tah"].set(money0(q("SELECT ISNULL(SUM(Tutar), 0) FROM Odemeler WHERE YEAR(OdemeTarihi) = YEAR(GETDATE()) "
                                    "AND MONTH(OdemeTarihi) = MONTH(GETDATE())")), dt.date.today().strftime("%m.%Y"))
        self.kpi["izn"].set(q("SELECT COUNT(*) FROM Izinler WHERE Durum = N'Beklemede'"), "onay bekliyor")
        self.kpi["gor"].set(q("SELECT COUNT(*) FROM PersonelGorevleri WHERE Durum IN (N'Atandı', N'Devam Ediyor')"),
                            "atanmış / devam eden")
        self.kpi["dis"].set(q("SELECT COUNT(*) FROM vw_OgrenciSonHareket WHERE Konum = N'Dışarıda'"), "son hareketi çıkış")
        self.kpi["gec"].set(q("SELECT COUNT(*) FROM vw_TahakkukOzet WHERE GecikmeGun > 0"), "son ödeme tarihi geçmiş")
        res, _ = self.db.proc("sp_DolulukRaporu")
        self.occ.set_items([(f"{r[0]} Blok", f"{r[1]}  •  {r[2]} oda  •  {r[5]} boş yatak", r[4], r[6], r[3])
                            for r in res[0][1]])
        res, _ = self.db.proc("sp_DonemTahsilatRaporu")
        rows = res[0][1][-6:]
        self.chart.set_data([r[0] for r in rows], [r[2] for r in rows], [r[3] for r in rows])
        self.log.load(*self.db.query(
            "SELECT TOP (50) IslemZamani AS Zaman, TabloAdi AS Tablo, IslemTipi AS [İşlem], Aciklama AS [Açıklama] "
            "FROM IslemLoglari ORDER BY LogID DESC"))


# 2) Öğrenciler
class StudentsPage(Page):
    title = "Öğrenciler"
    subtitle = "Kayıt, güncelleme, yerleştirme ve hesap işlemleri"

    def build(self):
        self.action("Sil", self.delete, "danger", "trash")
        self.action("Hesap Özeti", self.account, "secondary", "file")
        self.action("Yerleştir", self.place, "secondary", "user-plus")
        self.action("Düzenle", self.edit, "secondary", "edit")
        self.action("Yeni Öğrenci", self.add, "primary", "plus")
        fb = self.filterbar()
        self.search = SearchBox("Ad, soyad veya T.C. ile ara", 300)
        t = self.debounce(self.refresh)
        self.search.textChanged.connect(lambda _: t.start())
        fb.addWidget(self.search)
        self.status = Combo(["Tüm öğrenciler", "Yurtta kalanlar", "Bekleme listesi", "Ayrılanlar"], 180)
        self.status.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.status)
        fb.addStretch()
        self.legend = label("", "muted")
        fb.addWidget(self.legend)

        row = QHBoxLayout()
        row.setSpacing(16)
        self.table = DataTable("Öğrenci Listesi")
        self.table.on_select(self.show_detail)
        self.table.on_double(lambda r: self.edit())
        row.addWidget(self.table, 1)
        self.detail = self._detail_panel()
        row.addWidget(self.detail)
        self.body.addLayout(row, 1)

    def _detail_panel(self):
        c = Card()
        c.setFixedWidth(300)
        top = QHBoxLayout()
        self.avatar = QLabel("?")
        self.avatar.setFixedSize(52, 52)
        self.avatar.setAlignment(Qt.AlignCenter)
        self.avatar.setStyleSheet(f"background:{T.PRIMARY_SOFT}; color:{T.PRIMARY}; border-radius:26px; "
                                  "font-size:15pt; font-weight:700;")
        top.addWidget(self.avatar)
        col = QVBoxLayout()
        col.setSpacing(4)
        self.d_name = label("Öğrenci seçiniz", "detailName", wrap=True)
        col.addWidget(self.d_name)
        self.d_badge = Badge("")
        bl = QHBoxLayout()
        bl.addWidget(self.d_badge)
        bl.addStretch()
        col.addLayout(bl)
        top.addLayout(col, 1)
        c.lay.addLayout(top)
        c.lay.addWidget(hline())
        self.d_rows = {}
        for k in ("T.C. Kimlik No", "Cinsiyet", "Üniversite", "Bölüm / Sınıf", "Telefon", "E-posta",
                  "Veli", "Veli Telefonu", "Konum"):
            c.lay.addWidget(label(k, "detailKey"))
            v = label("-", "detailVal", wrap=True)
            c.lay.addWidget(v)
            self.d_rows[k] = v
        c.lay.addWidget(hline())
        brow = QHBoxLayout()
        brow.addWidget(label("Kalan borç", "detailKey"))
        brow.addStretch()
        self.d_debt = label("-", "kpiValue")
        self.d_debt.setStyleSheet("font-size:14pt;")
        brow.addWidget(self.d_debt)
        c.lay.addLayout(brow)
        c.lay.addStretch()
        return c

    def show_detail(self, r):
        if not r:
            return
        name = r["Ad Soyad"]
        self.avatar.setText("".join(p[0] for p in name.split()[:2]).upper())
        self.d_name.setText(name)
        self.d_badge.set(r["Konum Durumu"])
        vals = {"T.C. Kimlik No": r["T.C."], "Cinsiyet": r["Cinsiyet"], "Üniversite": r["Üniversite"],
                "Bölüm / Sınıf": f"{r['Bölüm']}  •  {r['Sınıf']}. sınıf", "Telefon": r["Telefon"] or "-",
                "E-posta": r["E-posta"] or "-", "Veli": r["Veli"] or "-", "Veli Telefonu": r["Veli Tel"] or "-",
                "Konum": r["Konum"] or "Yerleşik değil"}
        for k, v in vals.items():
            self.d_rows[k].setText(str(v))
        debt = r["Borç"] or 0
        self.d_debt.setText(money(debt))
        self.d_debt.setStyleSheet(f"font-size:14pt; color:{'#d92d20' if debt > 0 else '#027a48'};")

    def refresh(self):
        s = f"%{self.search.text().strip()}%"
        flt = ["", " AND v.YatakID IS NOT NULL", " AND o.Durum = N'Aktif' AND v.YatakID IS NULL",
               " AND o.Durum = N'Ayrıldı'"][self.status.currentIndex()]
        cols, rows = self.db.query(
            "SELECT o.OgrenciID AS ID, o.Ad + ' ' + o.Soyad AS [Ad Soyad], o.TCKimlikNo AS [T.C.], "
            "CASE o.Cinsiyet WHEN 'E' THEN N'Erkek' ELSE N'Kız' END AS Cinsiyet, u.UniversiteAdi AS [Üniversite], "
            "o.Bolum AS [Bölüm], o.SinifDuzeyi AS [Sınıf], o.Telefon, o.Eposta AS [E-posta], o.VeliAdSoyad AS Veli, "
            "o.VeliTelefon AS [Veli Tel], ISNULL(v.BlokAdi + '-' + v.OdaNo + '/' + v.YatakNo, '') AS Konum, "
            "CASE WHEN o.Durum = N'Ayrıldı' THEN N'Ayrıldı' WHEN v.YatakID IS NULL THEN N'Beklemede' ELSE N'Aktif' END AS [Konum Durumu], "
            "(SELECT ISNULL(SUM(Kalan),0) FROM vw_TahakkukOzet t WHERE t.OgrenciID = o.OgrenciID) AS [Borç] "
            "FROM Ogrenciler o JOIN Universiteler u ON u.UniversiteID = o.UniversiteID "
            "LEFT JOIN vw_AktifYerlesimler v ON v.OgrenciID = o.OgrenciID "
            "WHERE (o.Ad + ' ' + o.Soyad LIKE ? OR o.TCKimlikNo LIKE ?)" + flt + " ORDER BY o.OgrenciID", (s, s))
        self.table.load(cols, rows, hidden=("T.C.", "Sınıf", "Telefon", "E-posta", "Veli", "Veli Tel", "Cinsiyet"),
                        alert=("Borç",), widths={"ID": 60})
        if not self.table.selected():
            self.table.select_first()
        borclu = sum(1 for r in rows if r[-1] and r[-1] > 0)
        self.legend.setText(f"{borclu} öğrencinin ödenmemiş borcu var")

    def _unis(self):
        return [f"{r[0]} - {r[1]}" for r in self.db.rows("SELECT UniversiteID, UniversiteAdi FROM Universiteler ORDER BY UniversiteAdi")]

    def add(self):
        def submit(v):
            if not all([v["tc"], v["ad"], v["soyad"], v["bolum"], v["veli"]]):
                raise ValueError("T.C., ad, soyad, bölüm ve veli alanları zorunludur.")
            res, _ = self.db.proc(
                "sp_OgrenciEkle", TCKimlikNo=v["tc"], Ad=v["ad"], Soyad=v["soyad"],
                Cinsiyet="E" if v["cins"] == "Erkek" else "K", DogumTarihi=parse_date(v["dogum"], "Doğum tarihi"),
                Telefon=v["tel"], Eposta=v["eposta"], UniversiteID=id_of(v["uni"]), Bolum=v["bolum"],
                SinifDuzeyi=int(v["sinif"] or 1), VeliAdSoyad=v["veli"], VeliTelefon=v["velitel"],
                Yerlestir=1 if v["yatak"].startswith("Otomatik") else 0, YatakID=None)
            msg = f"{v['ad']} {v['soyad']} kaydedildi."
            for cols, rows in res:
                if "BlokAdi" in cols and rows:
                    r = dict(zip(cols, rows[0]))
                    msg += f" Yatak: {r['BlokAdi']}-{r['OdaNo']}/{r['YatakNo']}"
            self.app.toast(msg)
            self.refresh()

        FormDialog(self, "Yeni Öğrenci Kaydı", [
            ("tc", "T.C. Kimlik No", "entry", ""), ("cins", "Cinsiyet", "combo", ["Erkek", "Kız"]),
            ("ad", "Ad", "entry", ""), ("soyad", "Soyad", "entry", ""),
            ("dogum", "Doğum Tarihi", "date", "01.01.2006"), ("tel", "Telefon", "entry", ""),
            ("eposta", "E-posta", "entry", ""), ("uni", "Üniversite", "combo", self._unis()),
            ("bolum", "Bölüm", "entry", ""), ("sinif", "Sınıf (0-6)", "combo", ["1", "2", "3", "4", "5", "6", "0"]),
            ("veli", "Veli Ad Soyad", "entry", ""), ("velitel", "Veli Telefonu", "entry", ""),
            ("yatak", "Yerleştirme", "combo", ["Şimdi yerleştirme", "Otomatik (uygun ilk boş yatak)"]),
        ], submit, subtitle="Kayıt sp_OgrenciEkle ile yapılır; T.C., telefon ve yaş kuralları veritabanında denetlenir.").exec()

    def edit(self):
        r = self.table.selected()
        if not self.need(r, "öğrenci"):
            return
        cols, rows = self.db.query("SELECT * FROM Ogrenciler WHERE OgrenciID = ?", (r["ID"],))
        o = dict(zip(cols, rows[0]))

        def submit(v):
            self.db.proc("sp_OgrenciGuncelle", OgrenciID=r["ID"], Telefon=v["tel"], Eposta=v["eposta"],
                         Bolum=v["bolum"], SinifDuzeyi=int(v["sinif"]), VeliAdSoyad=v["veli"], VeliTelefon=v["velitel"])
            self.app.toast("Öğrenci bilgileri güncellendi.")
            self.refresh()

        FormDialog(self, "Öğrenci Bilgilerini Düzenle", [
            ("tel", "Telefon", "entry", ""), ("eposta", "E-posta", "entry", ""), ("bolum", "Bölüm", "entry", ""),
            ("sinif", "Sınıf (0-6)", "combo", ["0", "1", "2", "3", "4", "5", "6"]),
            ("veli", "Veli Ad Soyad", "entry", ""), ("velitel", "Veli Telefonu", "entry", ""),
        ], submit, subtitle=r["Ad Soyad"], columns=2,
            initial={"tel": o["Telefon"], "eposta": o["Eposta"], "bolum": o["Bolum"], "sinif": str(o["SinifDuzeyi"]),
                     "veli": o["VeliAdSoyad"], "velitel": o["VeliTelefon"]}).exec()

    def place(self):
        r = self.table.selected()
        if not self.need(r, "öğrenci"):
            return
        if r["Konum"]:
            return self.app.message("Zaten yerleşik", "Öğrenci bir yatakta kalıyor. Oda Değişikliği sayfasını kullanın.")
        if r["Konum Durumu"] == "Ayrıldı":
            return self.app.message("Yerleştirilemez", "Yurttan ayrılmış öğrenci yerleştirilemez.", "warning")
        beds = ["Otomatik (uygun ilk boş yatak)"] + self.empty_beds("E" if r["Cinsiyet"] == "Erkek" else "K")

        def submit(v):
            res, _ = self.db.proc("sp_OgrenciYerlestir", OgrenciID=r["ID"], YatakID=id_of(v["yatak"]))
            x = dict(zip(res[0][0], res[0][1][0]))
            self.app.toast(f"{x['AdSoyad']} → {x['BlokAdi']}-{x['OdaNo']}/{x['YatakNo']} yatağına yerleştirildi.")
            self.refresh()

        FormDialog(self, "Yatağa Yerleştir", [("yatak", "Yatak", "search", beds)], submit,
                   subtitle=f"{r['Ad Soyad']} için yalnızca kendi cinsiyetine ait bloklardaki boş yataklar listelenir.",
                   ok_text="Yerleştir").exec()

    def account(self):
        r = self.table.selected()
        if not self.need(r, "öğrenci"):
            return
        res, _ = self.db.proc("sp_OgrenciHesapOzeti", OgrenciID=r["ID"])
        cols, rows = res[0]
        from PySide6.QtWidgets import QDialog
        d = QDialog(self)
        d.setWindowTitle("Hesap Özeti")
        d.resize(860, 440)
        lay = QVBoxLayout(d)
        lay.setContentsMargins(24, 20, 24, 20)
        lay.addWidget(label(f"Hesap Özeti — {r['Ad Soyad']}", "dialogTitle"))
        toplam = sum(dict(zip(cols, x))["Kalan"] for x in rows)
        lay.addWidget(label(f"Toplam kalan borç: {money(toplam)}", "muted"))
        t = DataTable(card=False)
        lay.addWidget(t, 1)
        t.load(cols, rows, alert=("Kalan",))
        bar = QHBoxLayout()
        bar.addStretch()
        bar.addWidget(button("Kapat", d.accept, "primary"))
        lay.addLayout(bar)
        d.exec()

    def delete(self):
        r = self.table.selected()
        if not self.need(r, "öğrenci"):
            return
        if ask(self, "Öğrenci silinsin mi?", f"{r['Ad Soyad']} kaydı silinecek. Geçmişi (yerleşim, ödeme) olan "
                                             "öğrenciler veritabanı tarafından silinmez.", "Sil", danger=True):
            self.run(lambda: self.db.proc("sp_OgrenciSil", OgrenciID=r["ID"]), "Öğrenci kaydı silindi.")


# 3) Odalar ve yataklar
class RoomsPage(Page):
    title = "Odalar ve Yataklar"
    subtitle = "Kapasite, doluluk ve oda durumu yönetimi"

    def build(self):
        self.action("Aktif Yap", lambda: self.set_room("Aktif"), "secondary", "check")
        self.action("Bakıma Al", lambda: self.set_room("Bakımda"), "secondary", "tool")
        self.action("Yeni Oda", self.add_room, "primary", "plus")
        pills = QHBoxLayout()
        pills.setSpacing(10)
        self.pills = {}
        for k, t, kind in (("top", "toplam yatak", "gray"), ("dolu", "dolu", "info"), ("bos", "boş", "success"),
                           ("ariza", "arızalı / bakımda", "danger")):
            p = StatPill(t, kind)
            pills.addWidget(p)
            self.pills[k] = p
        pills.addStretch()
        self.body.addLayout(pills)
        fb = self.filterbar()
        self.blok = Combo(["Tüm bloklar"], 160)
        self.blok.currentIndexChanged.connect(lambda _: self.refresh())
        self.durum = Combo(["Tüm yataklar", "Boş", "Dolu", "Arızalı"], 160)
        self.durum.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.blok)
        fb.addWidget(self.durum)
        fb.addStretch()
        fb.addWidget(label("Oda durumunu değiştirmek için listeden bir yatak satırı seçin", "muted"))
        self.table = DataTable("Yatak Listesi")
        self.body.addWidget(self.table, 1)

    def refresh(self):
        self.blok.set_items(["Tüm bloklar"] + [f"{r[0]} Blok" for r in self.db.rows("SELECT BlokAdi FROM Bloklar ORDER BY BlokAdi")])
        where, params = ["1=1"], []
        if self.blok.currentIndex() > 0:
            where.append("BlokAdi = ?")
            params.append(self.blok.currentText().split()[0])
        if self.durum.currentIndex() > 0:
            where.append("YatakDurum = ?")
            params.append(self.durum.currentText())
        cols, rows = self.db.query(
            "SELECT OdaID, BlokAdi + N' Blok' AS Blok, OdaNo AS Oda, YatakNo AS Yatak, Kat, "
            "CASE Cinsiyet WHEN 'E' THEN N'Erkek' ELSE N'Kız' END AS Cinsiyet, OdaTipi AS [Oda Tipi], "
            "AylikUcret AS [Aylık Ücret], OdaDurum AS [Oda Durumu], YatakDurum AS [Yatak Durumu], "
            "ISNULL(OgrenciAdSoyad, '') AS [Kalan Öğrenci] "
            "FROM vw_YatakDurum WHERE " + " AND ".join(where) + " ORDER BY BlokAdi, OdaNo, YatakNo", params)
        self.table.load(cols, rows, hidden=("OdaID",))
        t = self.db.rows("SELECT COUNT(*), SUM(CASE WHEN Durum = N'Dolu' THEN 1 ELSE 0 END), "
                         "SUM(CASE WHEN Durum = N'Boş' THEN 1 ELSE 0 END), "
                         "SUM(CASE WHEN Durum = N'Arızalı' THEN 1 ELSE 0 END) FROM Yataklar")[0]
        for k, v in zip(("top", "dolu", "bos", "ariza"), t):
            self.pills[k].set(v)

    def add_room(self):
        bloks = [f"{r[0]} - {r[1]} Blok ({'Erkek' if r[2] == 'E' else 'Kız'}, {r[3]} kat)" for r in
                 self.db.rows("SELECT BlokID, BlokAdi, Cinsiyet, KatSayisi FROM Bloklar ORDER BY BlokAdi")]
        tipler = [f"{r[0]} - {r[1]} ({r[2]} kişilik, {fmt(r[3])} ₺)" for r in
                  self.db.rows("SELECT OdaTipID, TipAdi, Kapasite, AylikUcret FROM OdaTipleri ORDER BY Kapasite")]

        def submit(v):
            if not v["no"]:
                raise ValueError("Oda numarası giriniz.")
            self.db.proc("sp_OdaEkle", BlokID=id_of(v["blok"]), OdaNo=v["no"], Kat=int(v["kat"] or 0),
                         OdaTipID=id_of(v["tip"]))
            self.app.toast(f"Oda {v['no']} eklendi; yatakları trigger ile otomatik oluşturuldu.")
            self.refresh()

        FormDialog(self, "Yeni Oda", [("blok", "Blok", "combo", bloks), ("no", "Oda No", "entry", ""),
                                      ("kat", "Kat", "entry", "1"), ("tip", "Oda Tipi", "combo", tipler)], submit,
                   subtitle="Oda tipi kapasitesi kadar yatak otomatik oluşturulur.").exec()

    def set_room(self, durum):
        r = self.table.selected()
        if not self.need(r, "oda / yatak satırı"):
            return
        self.run(lambda: self.db.proc("sp_OdaDurumDegistir", OdaID=r["OdaID"], Durum=durum),
                 f"{r['Blok']} {r['Oda']} numaralı oda: {durum}")


# 4) Oda değişikliği
class RoomChangePage(Page):
    title = "Oda Değişikliği"
    subtitle = "Tek transaction: eski yerleşim kapanır, yenisi açılır, değişiklik geçmişe yazılır"

    def build(self):
        row = QHBoxLayout()
        row.setSpacing(16)
        f = form_card("Yeni Oda Değişikliği", "Yalnızca aynı cinsiyet bloklarındaki boş yataklar listelenir")
        self.ogr = field(f, "Öğrenci", Combo(searchable=True))
        self.ogr.currentIndexChanged.connect(lambda _: self.on_student())
        self.info = InfoBox(["Mevcut yatak", "Oda tipi"])
        f.lay.addWidget(self.info)
        self.yatak = field(f, "Yeni yatak", Combo(searchable=True))
        self.gerekce = field(f, "Gerekçe", QLineEdit())
        self.gerekce.setPlaceholderText("Örn. oda arkadaşı uyumsuzluğu")
        self.pers = field(f, "Onaylayan personel", Combo())
        f.lay.addSpacing(6)
        f.lay.addWidget(button("Oda Değişikliğini Yap", self.change, "primary", "swap"))
        f.lay.addStretch()
        row.addWidget(f)
        self.table = DataTable("Değişiklik Geçmişi")
        row.addWidget(self.table, 1)
        self.body.addLayout(row, 1)

    def refresh(self):
        self.ogr.set_items(self.active_students(placed=True))
        self.pers.set_items(self.active_staff())
        self.on_student()
        self.table.load(*self.db.query(
            "SELECT d.DegisiklikTarihi AS Tarih, o.Ad + ' ' + o.Soyad AS [Öğrenci], "
            "be.BlokAdi + '-' + oe.OdaNo + '/' + ye.YatakNo AS [Eski], "
            "bn.BlokAdi + '-' + oy.OdaNo + '/' + yn.YatakNo AS [Yeni], d.Gerekce AS [Gerekçe], "
            "ISNULL(p.Ad + ' ' + p.Soyad, '') AS Onaylayan FROM OdaDegisiklikleri d "
            "JOIN Ogrenciler o ON o.OgrenciID = d.OgrenciID "
            "JOIN Yataklar ye ON ye.YatakID = d.EskiYatakID JOIN Odalar oe ON oe.OdaID = ye.OdaID JOIN Bloklar be ON be.BlokID = oe.BlokID "
            "JOIN Yataklar yn ON yn.YatakID = d.YeniYatakID JOIN Odalar oy ON oy.OdaID = yn.OdaID JOIN Bloklar bn ON bn.BlokID = oy.BlokID "
            "LEFT JOIN Personeller p ON p.PersonelID = d.PersonelID ORDER BY d.DegisiklikID DESC"))

    def on_student(self):
        oid = id_of(self.ogr.value())
        if not oid:
            return
        r = self.db.rows("SELECT BlokAdi + '-' + OdaNo + '/' + YatakNo, OdaTipi, Cinsiyet FROM vw_AktifYerlesimler "
                         "WHERE OgrenciID = ?", (oid,))
        if r:
            self.info.set("Mevcut yatak", r[0][0], T.PRIMARY)
            self.info.set("Oda tipi", r[0][1])
            self.yatak.set_items(self.empty_beds(r[0][2]), keep=False)

    def change(self):
        oid, yid = id_of(self.ogr.value()), id_of(self.yatak.value())
        if not oid or not yid:
            return self.app.message("Eksik bilgi", "Öğrenci ve yeni yatak seçiniz.", "warning")
        res = self.run(lambda: self.db.proc("sp_OdaDegistir", OgrenciID=oid, YeniYatakID=yid,
                                            Gerekce=self.gerekce.text().strip(), PersonelID=id_of(self.pers.value())))
        if res:
            x = dict(zip(res[0][0][0], res[0][0][1][0]))
            self.app.toast(f"{x['AdSoyad']} yeni yatağı: {x['BlokAdi']}-{x['OdaNo']}/{x['YatakNo']}")
            self.gerekce.clear()


# 5) Ödemeler
class PaymentsPage(Page):
    title = "Ücret ve Ödemeler"
    subtitle = "Aylık tahakkuk, ödeme alma ve ödeme iptali"

    def build(self):
        self.action("Aylık Tahakkuk Oluştur", self.accrue, "secondary", "calendar")
        fb = self.filterbar()
        self.search = SearchBox("Öğrenci ara", 240)
        t = self.debounce(self.refresh)
        self.search.textChanged.connect(lambda _: t.start())
        fb.addWidget(self.search)
        self.donem = Combo(["Tüm dönemler"], 150)
        self.donem.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.donem)
        self.flt = Combo(["Tüm durumlar", "Ödenmedi", "Kısmi Ödendi", "Ödendi", "Gecikmiş"], 160)
        self.flt.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.flt)
        fb.addStretch()
        self.sum_lbl = label("", "muted")
        fb.addWidget(self.sum_lbl)

        row = QHBoxLayout()
        row.setSpacing(16)
        self.table = DataTable("Tahakkuklar")
        self.table.on_select(self.on_select)
        row.addWidget(self.table, 1)

        side = Card("Ödeme Al", "Listeden bir tahakkuk seçin")
        side.setFixedWidth(360)
        self.sel_name = label("—", "detailName", wrap=True)
        side.lay.addWidget(self.sel_name)
        self.sel_badge = Badge("")
        bl = QHBoxLayout()
        bl.addWidget(self.sel_badge)
        bl.addStretch()
        side.lay.addLayout(bl)
        self.info = InfoBox(["Dönem", "Tutar", "Ödenen", "Kalan", "Son ödeme"])
        side.lay.addWidget(self.info)
        prow = QHBoxLayout()
        prow.setSpacing(8)
        self.tutar = QLineEdit()
        self.tutar.setPlaceholderText("Tutar (₺)")
        self.yontem = Combo(["Nakit", "Kredi Kartı", "Havale/EFT"])
        prow.addWidget(self.tutar, 1)
        prow.addWidget(self.yontem, 1)
        side.lay.addWidget(label("Ödeme tutarı ve yöntemi", "fieldLabel"))
        side.lay.addLayout(prow)
        side.lay.addWidget(button("Ödemeyi Kaydet", self.pay, "success", "check"))
        side.lay.addSpacing(4)
        side.lay.addWidget(hline())
        side.lay.addWidget(label("Bu tahakkukun ödemeleri", "sectionTitle"))
        self.pays = DataTable(card=False, empty_text="Henüz ödeme yok")
        self.pays.setMinimumHeight(130)
        side.lay.addWidget(self.pays, 1)
        side.lay.addWidget(button("Seçili Ödemeyi İptal Et", self.cancel, "danger", "x"))
        row.addWidget(side)
        self.body.addLayout(row, 1)
        self.current = None

    def refresh(self):
        self.donem.set_items(["Tüm dönemler"] + [r[0] for r in self.db.rows(
            "SELECT DISTINCT Donem FROM Tahakkuklar ORDER BY Donem DESC")])
        s = f"%{self.search.text().strip()}%"
        where, params = "AdSoyad LIKE ?", [s]
        if self.donem.currentIndex() > 0:
            where += " AND Donem = ?"
            params.append(self.donem.currentText())
        f = self.flt.currentText()
        if f == "Gecikmiş":
            where += " AND GecikmeGun > 0"
        elif self.flt.currentIndex() > 0:
            where += " AND Durum = ?"
            params.append(f)
        cols, rows = self.db.query(
            "SELECT TahakkukID AS ID, AdSoyad AS [Öğrenci], Donem AS [Dönem], Tutar, Odenen AS [Ödenen], Kalan, "
            "SonOdemeTarihi AS [Son Ödeme], Durum, GecikmeGun AS [Gecikme (gün)] FROM vw_TahakkukOzet "
            f"WHERE {where} ORDER BY Donem DESC, AdSoyad", params)
        self.table.load(cols, rows, hidden=("ID",), alert=("Kalan", "Gecikme (gün)"))
        kalan = sum(r[5] for r in rows)
        self.sum_lbl.setText(f"Listelenen kalan: {money(kalan)}")
        if not self.table.selected():
            self.table.select_first()
        if self.current:
            self.load_payments(self.current)

    def on_select(self, r):
        if not r:
            return
        self.current = r["ID"]
        self.sel_name.setText(r["Öğrenci"])
        self.sel_badge.set(r["Durum"])
        self.info.set("Dönem", r["Dönem"])
        self.info.set("Tutar", money(r["Tutar"]))
        self.info.set("Ödenen", money(r["Ödenen"]), "#027a48")
        self.info.set("Kalan", money(r["Kalan"]), "#d92d20" if r["Kalan"] > 0 else None)
        self.info.set("Son ödeme", fmt(r["Son Ödeme"]) + (f"  ({r['Gecikme (gün)']} gün gecikme)" if r["Gecikme (gün)"] else ""))
        self.tutar.setText(fmt(r["Kalan"]) if r["Kalan"] > 0 else "")
        self.load_payments(r["ID"])

    def load_payments(self, tid):
        self.pays.load(*self.db.query(
            "SELECT OdemeID AS ID, MakbuzNo AS Makbuz, Tutar, CAST(OdemeTarihi AS DATE) AS Tarih, OdemeYontemi AS [Yöntem] "
            "FROM Odemeler WHERE TahakkukID = ? ORDER BY OdemeID", (tid,)), hidden=("ID", "Yöntem"))

    def pay(self):
        if not self.current:
            return self.app.message("Seçim yapılmadı", "Önce bir tahakkuk seçiniz.")
        res = self.run(lambda: self.db.proc("sp_OdemeYap", TahakkukID=self.current,
                                            Tutar=parse_money(self.tutar.text()), OdemeYontemi=self.yontem.currentText()))
        if res:
            x = dict(zip(res[0][0][0], res[0][0][1][0]))
            self.app.toast(f"Ödeme alındı — Makbuz {x['MakbuzNo']}, {money(x['Tutar'])}. Durum: {x['TahakkukDurumu']}")

    def cancel(self):
        r = self.pays.selected()
        if not self.need(r, "ödeme (sağ paneldeki listeden)"):
            return
        if ask(self, "Ödeme iptal edilsin mi?", f"{r['Makbuz']} numaralı {money(r['Tutar'])} tutarındaki ödeme "
                                               "silinecek; tahakkuk durumu trigger ile yeniden hesaplanır.", "İptal Et", True):
            self.run(lambda: self.db.proc("sp_OdemeIptal", OdemeID=r["ID"]), "Ödeme iptal edildi.")

    def accrue(self):
        def submit(v):
            d = v["donem"].strip()
            res, _ = self.db.proc("sp_AylikTahakkukOlustur", Donem=d)
            self.app.toast(f"{d} dönemi için {res[0][1][0][0]} öğrenciye tahakkuk oluşturuldu.")
            self.refresh()

        FormDialog(self, "Aylık Tahakkuk Oluştur", [("donem", "Dönem (YYYY-AA)", "entry", dt.date.today().strftime("%Y-%m"))],
                   submit, subtitle="Yurtta kalan ve o dönem tahakkuku olmayan tüm öğrencilere oda ücreti kadar "
                                    "borç kaydı açılır (transaction).", ok_text="Oluştur").exec()


# 6) İzinler
class LeavesPage(Page):
    title = "İzinler"
    subtitle = "İzin talebi, onay ve red işlemleri"

    def build(self):
        self.action("Reddet", lambda: self.decide(0), "danger", "x")
        self.action("Onayla", lambda: self.decide(1), "secondary", "check")
        self.action("Yeni İzin Talebi", self.add, "primary", "plus")
        fb = self.filterbar()
        self.flt = Combo(["Tüm talepler", "Beklemede", "Onaylandı", "Reddedildi"], 170)
        self.flt.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.flt)
        fb.addStretch()
        fb.addWidget(label("Karar veren", "fieldLabel"))
        self.pers = Combo(width=280)
        fb.addWidget(self.pers)
        self.table = DataTable("İzin Talepleri")
        self.body.addWidget(self.table, 1)

    def refresh(self):
        self.pers.set_items(self.active_staff())
        where, params = "", []
        if self.flt.currentIndex() > 0:
            where, params = "WHERE z.Durum = ?", [self.flt.currentText()]
        self.table.load(*self.db.query(
            "SELECT z.IzinID AS ID, o.Ad + ' ' + o.Soyad AS [Öğrenci], z.IzinTuru AS [Tür], z.BaslangicTarihi AS [Başlangıç], "
            "z.BitisTarihi AS [Bitiş], DATEDIFF(DAY, z.BaslangicTarihi, z.BitisTarihi) + 1 AS [Gün], "
            "z.GidilecekAdres AS Adres, z.Durum, ISNULL(p.Ad + ' ' + p.Soyad, '') AS [Karar Veren], z.TalepTarihi AS [Talep] "
            "FROM Izinler z JOIN Ogrenciler o ON o.OgrenciID = z.OgrenciID "
            f"LEFT JOIN Personeller p ON p.PersonelID = z.OnaylayanPersonelID {where} ORDER BY z.IzinID DESC", params),
            widths={"ID": 60, "Gün": 64})

    def add(self):
        def submit(v):
            self.db.proc("sp_IzinTalebiOlustur", OgrenciID=id_of(v["ogr"]), IzinTuru=v["tur"],
                         BaslangicTarihi=parse_date(v["bas"], "Başlangıç"), BitisTarihi=parse_date(v["bit"], "Bitiş"),
                         GidilecekAdres=v["adres"])
            self.app.toast("İzin talebi oluşturuldu.")
            self.refresh()

        FormDialog(self, "Yeni İzin Talebi", [
            ("ogr", "Öğrenci", "search", self.active_students(placed=True)),
            ("tur", "İzin türü", "combo", ["Hafta Sonu", "Resmi Tatil", "Sağlık", "Ailevi", "Diğer"]),
            ("bas", "Başlangıç", "date", ""), ("bit", "Bitiş", "date", ""), ("adres", "Gidilecek adres", "entry", ""),
        ], submit, subtitle="Aynı öğrencinin çakışan izin talepleri veritabanı tarafından reddedilir.").exec()

    def decide(self, onay):
        r = self.table.selected()
        if not self.need(r, "izin talebi"):
            return
        self.run(lambda: self.db.proc("sp_IzinKarar", IzinID=r["ID"], PersonelID=id_of(self.pers.value()), Onay=onay),
                 f"{r['Öğrenci']} izni " + ("onaylandı." if onay else "reddedildi."))


# 7) Giriş - çıkış
class GatePage(Page):
    title = "Giriş - Çıkış"
    subtitle = "Kapı hareketleri ve öğrencilerin anlık konumu"

    def build(self):
        c = Card()
        r = QHBoxLayout()
        r.setSpacing(12)
        r.addWidget(label("Öğrenci", "fieldLabel"))
        self.ogr = Combo(width=300, searchable=True)
        self.ogr.currentIndexChanged.connect(lambda _: self.on_student())
        r.addWidget(self.ogr)
        r.addWidget(label("Kapı", "fieldLabel"))
        self.kapi = Combo(["Ana Kapı", "Arka Kapı", "Otopark Kapısı"], 160)
        r.addWidget(self.kapi)
        self.konum = Badge("")
        r.addWidget(self.konum)
        r.addStretch()
        r.addWidget(button("Giriş Kaydet", lambda: self.move("Giriş"), "success", "door"))
        r.addWidget(button("Çıkış Kaydet", lambda: self.move("Çıkış"), "danger", "logout"))
        c.lay.addLayout(r)
        self.body.addWidget(c)
        row = QHBoxLayout()
        row.setSpacing(16)
        self.table = DataTable("Son Hareketler")
        row.addWidget(self.table, 3)
        self.out = DataTable("Şu An Dışarıda Olanlar", "İzinli / izinsiz durumu ile")
        row.addWidget(self.out, 2)
        self.body.addLayout(row, 1)

    def refresh(self):
        self.ogr.set_items(self.active_students(placed=True))
        self.on_student()
        self.table.load(*self.db.query(
            "SELECT TOP (300) g.HareketID AS ID, g.HareketZamani AS Zaman, o.Ad + ' ' + o.Soyad AS [Öğrenci], "
            "g.HareketTipi AS Hareket, g.Kapi AS [Kapı] FROM GirisCikislar g JOIN Ogrenciler o ON o.OgrenciID = g.OgrenciID "
            "ORDER BY g.HareketZamani DESC, g.HareketID DESC"), hidden=("ID",))
        self.out.load(*self.db.query(
            "SELECT s.AdSoyad AS [Öğrenci], s.HareketZamani AS [Çıkış], "
            "CASE WHEN EXISTS (SELECT 1 FROM Izinler z WHERE z.OgrenciID = s.OgrenciID AND z.Durum = N'Onaylandı' "
            "AND CAST(GETDATE() AS DATE) BETWEEN z.BaslangicTarihi AND z.BitisTarihi) THEN N'İzinli' ELSE N'İzinsiz' END AS [İzin] "
            "FROM vw_OgrenciSonHareket s WHERE s.Konum = N'Dışarıda' ORDER BY s.HareketZamani"))

    def on_student(self):
        oid = id_of(self.ogr.value())
        if oid:
            k = self.db.scalar("SELECT Konum FROM vw_OgrenciSonHareket WHERE OgrenciID = ?", (oid,))
            self.konum.set(k or "Kayıt yok", None if k else "gray")

    def move(self, tip):
        oid = id_of(self.ogr.value())
        if not oid:
            return self.app.message("Seçim yapılmadı", "Öğrenci seçiniz.")
        res = self.run(lambda: self.db.proc("sp_GirisCikisKaydet", OgrenciID=oid, HareketTipi=tip, Kapi=self.kapi.currentText()))
        if res is not None:
            note = " ".join(res[1])
            self.app.toast(f"{self.ogr.value().split(' - ')[1]}: {tip} kaydedildi. {note}",
                           "warning" if "izinsiz" in note.lower() else "success")


# 8) Personel ve görevler
class StaffPage(Page):
    title = "Personel ve Görevler"
    subtitle = "Personel kayıtları, görev atama ve takibi"

    def build(self):
        tabs = QTabWidget()
        tabs.setDocumentMode(True)
        self.body.addWidget(tabs, 1)
        t1, t2 = QWidget(), QWidget()
        tabs.addTab(t1, "Personel")
        tabs.addTab(t2, "Görevler")

        l1 = QVBoxLayout(t1)
        l1.setContentsMargins(0, 14, 0, 0)
        l1.setSpacing(12)
        b1 = QHBoxLayout()
        b1.addWidget(label("Silinen personel geçmişi korunmak için pasife alınır (INSTEAD OF DELETE)", "muted"))
        b1.addStretch()
        b1.addWidget(button("Pasife Al", self.deactivate, "danger", "power"))
        b1.addWidget(button("Maaş Güncelle", self.salary, "secondary", "money"))
        b1.addWidget(button("Yeni Personel", self.add_staff, "primary", "plus"))
        l1.addLayout(b1)
        self.staff = DataTable("Personel Listesi")
        l1.addWidget(self.staff, 1)

        l2 = QVBoxLayout(t2)
        l2.setContentsMargins(0, 14, 0, 0)
        l2.setSpacing(12)
        b2 = QHBoxLayout()
        self.gflt = Combo(["Açık görevler", "Tümü", "Tamamlandı", "Geciken"], 170)
        self.gflt.currentIndexChanged.connect(lambda _: self.refresh())
        b2.addWidget(self.gflt)
        b2.addStretch()
        b2.addWidget(button("İptal Et", lambda: self.set_task("İptal"), "danger", "x"))
        b2.addWidget(button("Devam Ediyor", lambda: self.set_task("Devam Ediyor"), "secondary", "clock"))
        b2.addWidget(button("Tamamlandı", lambda: self.set_task("Tamamlandı"), "secondary", "check"))
        b2.addWidget(button("Görev Ata", self.assign, "primary", "plus"))
        l2.addLayout(b2)
        self.tasks = DataTable("Görevler")
        l2.addWidget(self.tasks, 1)

    def refresh(self):
        self.staff.load(*self.db.query(
            "SELECT p.PersonelID AS ID, p.Ad + ' ' + p.Soyad AS [Ad Soyad], u.UnvanAdi AS [Unvan], p.Telefon, p.Eposta AS [E-posta], "
            "p.IseGirisTarihi AS [İşe Giriş], p.Maas AS [Maaş], CASE WHEN p.Aktif = 1 THEN N'Aktif' ELSE N'Pasif' END AS Durum, "
            "(SELECT COUNT(*) FROM PersonelGorevleri g WHERE g.PersonelID = p.PersonelID AND g.Durum IN (N'Atandı', N'Devam Ediyor')) AS [Açık Görev] "
            "FROM Personeller p JOIN Unvanlar u ON u.UnvanID = p.UnvanID ORDER BY p.Aktif DESC, p.PersonelID"),
            widths={"ID": 60}, muted=lambda r: r["Durum"] == "Pasif")
        where = ["WHERE g.Durum IN (N'Atandı', N'Devam Ediyor')", "", "WHERE g.Durum = N'Tamamlandı'",
                 "WHERE g.Durum IN (N'Atandı', N'Devam Ediyor') AND g.SonTarih < CAST(GETDATE() AS DATE)"][self.gflt.currentIndex()]
        self.tasks.load(*self.db.query(
            "SELECT g.GorevID AS ID, g.GorevTanimi AS [Görev], p.Ad + ' ' + p.Soyad AS Personel, "
            "ISNULL(b.BlokAdi + N' Blok', N'Genel') AS Yer, g.Oncelik AS [Öncelik], g.AtamaTarihi AS Atama, "
            "g.SonTarih AS [Son Tarih], g.TamamlanmaTarihi AS Tamamlanma, g.Durum FROM PersonelGorevleri g "
            "JOIN Personeller p ON p.PersonelID = g.PersonelID "
            f"LEFT JOIN Bloklar b ON b.BlokID = g.BlokID {where} ORDER BY g.GorevID DESC"),
            widths={"ID": 60}, muted=lambda r: r["Durum"] in ("Tamamlandı", "İptal"))

    def add_staff(self):
        unv = [f"{r[0]} - {r[1]}" for r in self.db.rows("SELECT UnvanID, UnvanAdi FROM Unvanlar ORDER BY UnvanID")]

        def submit(v):
            self.db.proc("sp_PersonelEkle", TCKimlikNo=v["tc"], Ad=v["ad"], Soyad=v["soyad"], UnvanID=id_of(v["unvan"]),
                         Telefon=v["tel"], Eposta=v["eposta"], Maas=parse_money(v["maas"], "Maaş"))
            self.app.toast(f"{v['ad']} {v['soyad']} personel olarak eklendi.")
            self.refresh()

        FormDialog(self, "Yeni Personel", [("tc", "T.C. Kimlik No", "entry", ""), ("unvan", "Unvan", "combo", unv),
                                           ("ad", "Ad", "entry", ""), ("soyad", "Soyad", "entry", ""),
                                           ("tel", "Telefon", "entry", ""), ("eposta", "E-posta", "entry", ""),
                                           ("maas", "Maaş (₺)", "entry", "")], submit, columns=2).exec()

    def salary(self):
        r = self.staff.selected()
        if not self.need(r, "personel"):
            return

        def submit(v):
            self.db.execute("UPDATE Personeller SET Maas = ? WHERE PersonelID = ?", (parse_money(v["maas"], "Maaş"), r["ID"]))
            self.app.toast("Maaş güncellendi; değişiklik trigger ile işlem geçmişine yazıldı.")
            self.refresh()

        FormDialog(self, "Maaş Güncelle", [("maas", "Yeni maaş (₺)", "entry", fmt(r["Maaş"]))], submit,
                   subtitle=f"{r['Ad Soyad']} — mevcut: {money(r['Maaş'])}").exec()

    def deactivate(self):
        r = self.staff.selected()
        if not self.need(r, "personel"):
            return
        if ask(self, "Personel pasife alınsın mı?", f"{r['Ad Soyad']} pasife alınacak. Açık görevi olan personel "
                                                    "pasife alınamaz.", "Pasife Al", True):
            self.run(lambda: self.db.proc("sp_PersonelPasifeAl", PersonelID=r["ID"]), "Personel pasife alındı.")

    def assign(self):
        bloks = ["Genel"] + [f"{r[0]} - {r[1]} Blok" for r in self.db.rows("SELECT BlokID, BlokAdi FROM Bloklar")]

        def submit(v):
            if len(v["tanim"]) < 5:
                raise ValueError("Görev tanımı en az 5 karakter olmalıdır.")
            self.db.proc("sp_GorevAta", PersonelID=id_of(v["pers"]), GorevTanimi=v["tanim"],
                         SonTarih=parse_date(v["son"], "Son tarih"), Oncelik=v["onc"], BlokID=id_of(v["blok"]))
            self.app.toast("Görev atandı.")
            self.refresh()

        FormDialog(self, "Görev Ata", [("pers", "Personel", "combo", self.active_staff()),
                                       ("tanim", "Görev tanımı", "entry", ""), ("blok", "Yer", "combo", bloks),
                                       ("onc", "Öncelik", "combo", ["Normal", "Düşük", "Yüksek", "Acil"]),
                                       ("son", "Son tarih", "date", "")], submit).exec()

    def set_task(self, durum):
        r = self.tasks.selected()
        if not self.need(r, "görev"):
            return
        self.run(lambda: self.db.proc("sp_GorevDurumGuncelle", GorevID=r["ID"], Durum=durum), f"Görev durumu: {durum}")


# 9) Yurttan ayrılış
class LeavePage(Page):
    title = "Yurttan Ayrılış"
    subtitle = "Borç kontrolü yapılır; yatak otomatik boşaltılır, bekleyen izinler reddedilir"

    def build(self):
        row = QHBoxLayout()
        row.setSpacing(16)
        f = form_card("Ayrılış İşlemi", "Borcu olan öğrencinin ayrılışı trigger tarafından engellenir")
        self.ogr = field(f, "Öğrenci", Combo(searchable=True))
        self.ogr.currentIndexChanged.connect(lambda _: self.on_student())
        self.info = InfoBox(["Konum", "Kalan borç"])
        f.lay.addWidget(self.info)
        self.neden = field(f, "Ayrılış nedeni", Combo(["Kendi İsteği", "Mezuniyet", "Disiplin", "Nakil", "Diğer"]))
        self.acik = field(f, "Açıklama", QLineEdit())
        self.pers = field(f, "İşlemi yapan", Combo())
        self.tarih = field(f, "Ayrılış tarihi", DateEdit(width=150))
        f.lay.addSpacing(6)
        f.lay.addWidget(button("Ayrılışı Tamamla", self.leave, "dangerSolid", "logout"))
        f.lay.addStretch()
        row.addWidget(f)
        self.table = DataTable("Ayrılan Öğrenciler")
        row.addWidget(self.table, 1)
        self.body.addLayout(row, 1)

    def refresh(self):
        self.ogr.set_items(self.active_students())
        self.pers.set_items(self.active_staff())
        self.on_student()
        self.table.load(*self.db.query(
            "SELECT o.Ad + ' ' + o.Soyad AS [Öğrenci], a.AyrilisTarihi AS [Ayrılış], a.AyrilisNedeni AS Neden, "
            "ISNULL(a.Aciklama, '') AS [Açıklama], (SELECT MIN(BaslangicTarihi) FROM Yerlestirmeler y WHERE y.OgrenciID = o.OgrenciID) AS [İlk Giriş], "
            "(SELECT ISNULL(SUM(p.Tutar), 0) FROM Odemeler p JOIN Tahakkuklar t ON t.TahakkukID = p.TahakkukID WHERE t.OgrenciID = o.OgrenciID) AS [Toplam Ödeme], "
            "ISNULL(pr.Ad + ' ' + pr.Soyad, '') AS [İşlemi Yapan] FROM Ayrilislar a JOIN Ogrenciler o ON o.OgrenciID = a.OgrenciID "
            "LEFT JOIN Personeller pr ON pr.PersonelID = a.IslemiYapanPersonelID ORDER BY a.AyrilisID DESC"))

    def on_student(self):
        oid = id_of(self.ogr.value())
        if oid:
            b = self.db.scalar("SELECT ISNULL(SUM(Kalan), 0) FROM vw_TahakkukOzet WHERE OgrenciID = ?", (oid,))
            k = self.db.scalar("SELECT BlokAdi + '-' + OdaNo + '/' + YatakNo FROM vw_AktifYerlesimler WHERE OgrenciID = ?", (oid,))
            self.info.set("Konum", k or "Yerleşik değil")
            self.info.set("Kalan borç", money(b), "#d92d20" if b > 0 else "#027a48")

    def leave(self):
        oid = id_of(self.ogr.value())
        if not oid:
            return self.app.message("Seçim yapılmadı", "Öğrenci seçiniz.")
        name = self.ogr.value().split(" - ")[1]
        if not ask(self, "Ayrılış onayı", f"{name} için yurttan ayrılış işlemi yapılacak. Yatak boşaltılır ve "
                                          "bu işlem geri alınamaz.", "Ayrılışı Tamamla", True):
            return
        self.run(lambda: self.db.proc("sp_OgrenciAyrilis", OgrenciID=oid, AyrilisNedeni=self.neden.currentText(),
                                      Aciklama=self.acik.text().strip() or None, PersonelID=id_of(self.pers.value()),
                                      AyrilisTarihi=parse_date(self.tarih.value(), "Ayrılış tarihi")),
                 f"{name} yurttan ayrıldı; yatağı boşaltıldı.")


# 10) Raporlar (05_sorgular.sql + rapor SP'leri)
def load_report_queries():
    text = (SQL_DIR / "05_sorgular.sql").read_text(encoding="utf-8-sig")
    reports = []
    for b in re.split(r"^\s*GO\s*$", text, flags=re.MULTILINE):
        m = re.search(r"(S\d+)\s*-\s*(.+?)\n\s*İhtiyaç\s*:\s*(.+?)\n\s*Yapılar\s*:\s*(.+?)\n\s*-{5,}\s*\*/", b, re.S)
        if not m:
            continue
        reports.append({"code": m.group(1), "name": m.group(2).strip(), "need": m.group(3).strip(),
                        "struct": " ".join(x.strip() for x in m.group(4).splitlines()), "sql": b[m.end():].strip()})
    return reports


class ReportsPage(Page):
    title = "Raporlar ve Sorgular"
    subtitle = "05_sorgular.sql dosyasındaki sorgular ve raporlama prosedürleri"

    def build(self):
        self.action("Çalıştır", self.refresh, "primary", "play")
        self.reports = load_report_queries() + [
            {"code": "SP", "name": "Blok doluluk raporu", "need": "Kapasite raporu", "struct": "sp_DolulukRaporu",
             "proc": ("sp_DolulukRaporu", {})},
            {"code": "SP", "name": "Borçlu öğrenciler", "need": "Ödeme takibi", "struct": "sp_BorcluOgrenciler (parametreli)",
             "proc": ("sp_BorcluOgrenciler", {"MinBorc": 0})},
            {"code": "SP", "name": "Personel görev raporu", "need": "Personel yönetimi", "struct": "sp_PersonelGorevRaporu",
             "proc": ("sp_PersonelGorevRaporu", {})},
            {"code": "SP", "name": "Dönem tahsilat raporu", "need": "Muhasebe", "struct": "sp_DonemTahsilatRaporu",
             "proc": ("sp_DonemTahsilatRaporu", {})},
        ]
        row = QHBoxLayout()
        row.setSpacing(16)
        left = Card("Rapor listesi")
        left.setFixedWidth(320)
        self.list = QListWidget()
        self.list.setObjectName("reportList")
        self.list.setWordWrap(True)
        self.list.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        for r in self.reports:
            it = QListWidgetItem(f"{r['code']}   {r['name']}")
            it.setToolTip(r["name"])
            self.list.addItem(it)
        self.list.currentRowChanged.connect(lambda _: self.refresh())
        left.lay.addWidget(self.list, 1)
        row.addWidget(left)
        right = QVBoxLayout()
        right.setSpacing(16)
        info = Card()
        self.r_title = label("", "sectionTitle", wrap=True)
        info.lay.addWidget(self.r_title)
        g = QGridLayout()
        g.setHorizontalSpacing(12)
        g.setVerticalSpacing(6)
        g.addWidget(label("İhtiyaç", "detailKey"), 0, 0, Qt.AlignTop)
        self.r_need = label("", wrap=True)
        g.addWidget(self.r_need, 0, 1)
        g.addWidget(label("SQL yapıları", "detailKey"), 1, 0, Qt.AlignTop)
        self.r_struct = label("", wrap=True)
        g.addWidget(self.r_struct, 1, 1)
        g.setColumnStretch(1, 1)
        info.lay.addLayout(g)
        right.addWidget(info)
        self.table = DataTable("Sonuç")
        right.addLayout(QVBoxLayout())
        right.addWidget(self.table, 1)
        row.addLayout(right, 1)
        self.body.addLayout(row, 1)
        self.list.blockSignals(True)
        self.list.setCurrentRow(0)
        self.list.blockSignals(False)

    def refresh(self):
        i = max(self.list.currentRow(), 0)
        rep = self.reports[i]
        self.r_title.setText(f"{rep['code']} — {rep['name']}")
        self.r_need.setText(rep["need"])
        self.r_struct.setText(rep["struct"])
        try:
            res, _ = self.db.proc(rep["proc"][0], **rep["proc"][1]) if "proc" in rep else self.db.execute(rep["sql"])
        except DBError as e:
            return self.app.message("Sorgu hatası", str(e), "danger")
        cols, rows = res[-1] if res else ([], [])
        self.table.load(cols, rows)


# 11) İşlem geçmişi
class LogPage(Page):
    title = "İşlem Geçmişi"
    subtitle = "Trigger'lar tarafından otomatik tutulan kayıtlar (IslemLoglari)"

    def build(self):
        fb = self.filterbar()
        self.search = SearchBox("Açıklamada ara", 280)
        t = self.debounce(self.refresh)
        self.search.textChanged.connect(lambda _: t.start())
        fb.addWidget(self.search)
        self.flt = Combo(["Tüm tablolar"], 190)
        self.flt.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.flt)
        self.tip = Combo(["Tüm işlemler", "INSERT", "UPDATE", "DELETE"], 160)
        self.tip.currentIndexChanged.connect(lambda _: self.refresh())
        fb.addWidget(self.tip)
        fb.addStretch()
        self.table = DataTable("Kayıtlar")
        self.body.addWidget(self.table, 1)

    def refresh(self):
        self.flt.set_items(["Tüm tablolar"] + [r[0] for r in self.db.rows("SELECT DISTINCT TabloAdi FROM IslemLoglari ORDER BY 1")])
        where, params = ["Aciklama LIKE ?"], [f"%{self.search.text().strip()}%"]
        if self.flt.currentIndex() > 0:
            where.append("TabloAdi = ?")
            params.append(self.flt.currentText())
        if self.tip.currentIndex() > 0:
            where.append("IslemTipi = ?")
            params.append(self.tip.currentText())
        self.table.load(*self.db.query(
            "SELECT TOP (1000) LogID AS ID, IslemZamani AS Zaman, TabloAdi AS Tablo, IslemTipi AS [İşlem], KayitID AS [Kayıt], "
            "Aciklama AS [Açıklama], Kullanici AS [Kullanıcı] FROM IslemLoglari WHERE " + " AND ".join(where) +
            " ORDER BY LogID DESC", params), widths={"ID": 64, "Kayıt": 70})


PAGES = [
    ("GENEL", "Gösterge Paneli", "grid", DashboardPage),
    ("BARINMA", "Öğrenciler", "users", StudentsPage),
    (None, "Odalar ve Yataklar", "bed", RoomsPage),
    (None, "Oda Değişikliği", "swap", RoomChangePage),
    ("FİNANS", "Ücret ve Ödemeler", "wallet", PaymentsPage),
    ("HAREKETLER", "İzinler", "calendar", LeavesPage),
    (None, "Giriş - Çıkış", "door", GatePage),
    ("YÖNETİM", "Personel ve Görevler", "briefcase", StaffPage),
    (None, "Yurttan Ayrılış", "logout", LeavePage),
    ("RAPORLAMA", "Raporlar", "chart", ReportsPage),
    (None, "İşlem Geçmişi", "history", LogPage),
]
