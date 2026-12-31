from PySide6.QtWidgets import QGridLayout, QHBoxLayout

from .pages import InfoBox, Page
from .widgets import Card, DataTable, FormDialog, KpiCard, fmt, money, parse_date


class StudentPage(Page):
    """Öğrenci panelindeki sayfalar yalnızca giriş yapan öğrencinin kayıtlarını gösterir."""

    @property
    def oid(self):
        return self.app.user["id"]


# 1) Bilgilerim
class ProfilePage(StudentPage):
    title = "Bilgilerim"
    subtitle = "Kişisel bilgiler, oda ve borç durumu"

    KISISEL = ("T.C. Kimlik No", "Ad Soyad", "Cinsiyet", "Doğum Tarihi", "Telefon", "E-posta", "Veli", "Veli Telefonu")
    OKUL = ("Üniversite", "Bölüm", "Sınıf", "Kayıt Tarihi")
    ODA = ("Blok / Oda / Yatak", "Oda Tipi", "Aylık Ücret", "Yerleşim Tarihi")

    def build(self):
        grid = QGridLayout()
        grid.setSpacing(14)
        self.kpi = {}
        for i, (k, t, ic, kind) in enumerate([("borc", "Kalan Borç", "wallet", "danger"),
                                              ("konum", "Şu An", "door", "info"),
                                              ("izin", "Bekleyen İzin", "calendar", "warning")]):
            self.kpi[k] = KpiCard(t, ic, kind)
            grid.addWidget(self.kpi[k], 0, i)
        self.body.addLayout(grid)
        row = QHBoxLayout()
        row.setSpacing(16)
        self.boxes = {}
        for name, keys in (("Kişisel Bilgiler", self.KISISEL), ("Okul", self.OKUL), ("Oda Bilgisi", self.ODA)):
            c = Card(name)
            self.boxes[name] = InfoBox(keys)
            c.lay.addWidget(self.boxes[name])
            c.lay.addStretch()
            row.addWidget(c, 1)
        self.body.addLayout(row)
        self.body.addStretch()

    def refresh(self):
        r = self.db.rows(
            "SELECT o.TCKimlikNo, o.Ad + ' ' + o.Soyad, CASE o.Cinsiyet WHEN 'E' THEN N'Erkek' ELSE N'Kız' END, "
            "o.DogumTarihi, o.Telefon, o.Eposta, o.VeliAdSoyad, o.VeliTelefon, u.UniversiteAdi, o.Bolum, o.SinifDuzeyi, "
            "o.KayitTarihi, v.BlokAdi + '-' + v.OdaNo + '/' + v.YatakNo, v.OdaTipi, v.AylikUcret, v.BaslangicTarihi "
            "FROM Ogrenciler o JOIN Universiteler u ON u.UniversiteID = o.UniversiteID "
            "LEFT JOIN vw_AktifYerlesimler v ON v.OgrenciID = o.OgrenciID WHERE o.OgrenciID = ?", (self.oid,))[0]
        vals = [fmt(x) if x is not None else "-" for x in r]
        if r[14] is not None:
            vals[14] = money(r[14])
        for i, k in enumerate(self.KISISEL):
            self.boxes["Kişisel Bilgiler"].set(k, vals[i])
        for i, k in enumerate(self.OKUL):
            self.boxes["Okul"].set(k, vals[8 + i])
        for i, k in enumerate(self.ODA):
            self.boxes["Oda Bilgisi"].set(k, vals[12 + i] if r[12] else "Yerleşik değil")
        borc = self.db.scalar("SELECT ISNULL(SUM(Kalan), 0) FROM vw_TahakkukOzet WHERE OgrenciID = ?", (self.oid,))
        self.kpi["borc"].set(money(borc), "tüm dönemler")
        self.kpi["konum"].set(self.db.scalar("SELECT Konum FROM vw_OgrenciSonHareket WHERE OgrenciID = ?", (self.oid,))
                              or "Kayıt yok", "son kapı hareketine göre")
        self.kpi["izin"].set(self.db.scalar("SELECT COUNT(*) FROM Izinler WHERE OgrenciID = ? AND Durum = N'Beklemede'",
                                            (self.oid,)), "onay bekliyor")


# 2) Borçlarım
class MyDebtsPage(StudentPage):
    title = "Borçlarım"
    subtitle = "Dönem dönem yurt ücreti ve yapılan ödemeler"

    def build(self):
        self.ozet = DataTable("Hesap Özeti", "sp_OgrenciHesapOzeti")
        self.body.addWidget(self.ozet, 1)
        self.odemeler = DataTable("Ödemelerim", "Makbuz numaraları ile")
        self.body.addWidget(self.odemeler, 1)

    def refresh(self):
        res, _ = self.db.proc("sp_OgrenciHesapOzeti", OgrenciID=self.oid)
        self.ozet.load(*res[0], alert=("Kalan",))
        self.odemeler.load(*self.db.query(
            "SELECT p.MakbuzNo AS Makbuz, t.Donem AS [Dönem], p.Tutar, p.OdemeYontemi AS [Yöntem], p.OdemeTarihi AS Tarih "
            "FROM Odemeler p JOIN Tahakkuklar t ON t.TahakkukID = p.TahakkukID WHERE t.OgrenciID = ? "
            "ORDER BY p.OdemeTarihi DESC", (self.oid,)))


# 3) İzinlerim
class MyLeavesPage(StudentPage):
    title = "İzinlerim"
    subtitle = "İzin taleplerim ve sonuçları"

    def build(self):
        self.action("Yeni İzin Talebi", self.add, "primary", "plus")
        self.table = DataTable("İzin Taleplerim")
        self.body.addWidget(self.table, 1)

    def refresh(self):
        self.table.load(*self.db.query(
            "SELECT z.IzinID AS ID, z.IzinTuru AS [Tür], z.BaslangicTarihi AS [Başlangıç], z.BitisTarihi AS [Bitiş], "
            "DATEDIFF(DAY, z.BaslangicTarihi, z.BitisTarihi) + 1 AS [Gün], z.GidilecekAdres AS Adres, z.Durum, "
            "z.TalepTarihi AS [Talep] FROM Izinler z WHERE z.OgrenciID = ? ORDER BY z.IzinID DESC", (self.oid,)),
            hidden=("ID",))

    def add(self):
        def submit(v):
            self.db.proc("sp_IzinTalebiOlustur", OgrenciID=self.oid, IzinTuru=v["tur"],
                         BaslangicTarihi=parse_date(v["bas"], "Başlangıç"), BitisTarihi=parse_date(v["bit"], "Bitiş"),
                         GidilecekAdres=v["adres"])
            self.app.toast("İzin talebin oluşturuldu, yönetici onayı bekleniyor.")
            self.refresh()

        FormDialog(self, "Yeni İzin Talebi", [
            ("tur", "İzin türü", "combo", ["Hafta Sonu", "Resmi Tatil", "Sağlık", "Ailevi", "Diğer"]),
            ("bas", "Başlangıç", "date", ""), ("bit", "Bitiş", "date", ""), ("adres", "Gidilecek adres", "entry", ""),
        ], submit, subtitle="Geçmiş tarihe izin alınamaz. Talep yönetici tarafından onaylanır.").exec()


# 4) Giriş - çıkış geçmişim
class MyGatePage(StudentPage):
    title = "Giriş - Çıkış Geçmişim"
    subtitle = "Kapı hareketlerim"

    def build(self):
        self.table = DataTable("Hareketlerim")
        self.body.addWidget(self.table, 1)

    def refresh(self):
        self.table.load(*self.db.query(
            "SELECT TOP (300) HareketZamani AS Zaman, HareketTipi AS Hareket, Kapi AS [Kapı] FROM GirisCikislar "
            "WHERE OgrenciID = ? ORDER BY HareketZamani DESC, HareketID DESC", (self.oid,)))


STUDENT_PAGES = [
    ("ÖĞRENCİ", "Bilgilerim", "users", ProfilePage),
    (None, "Borçlarım", "wallet", MyDebtsPage),
    (None, "İzinlerim", "calendar", MyLeavesPage),
    (None, "Giriş - Çıkış Geçmişim", "door", MyGatePage),
]
