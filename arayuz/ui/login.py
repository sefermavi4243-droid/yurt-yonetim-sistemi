from PySide6.QtCore import Qt
from PySide6.QtWidgets import QDialog, QHBoxLayout, QLineEdit, QTabWidget, QVBoxLayout, QWidget

from db import DBError

from .widgets import IconChip, button, label, parse_date


class LoginDialog(QDialog):
    """Yönetici (kullanıcı adı + şifre) veya öğrenci (T.C. + doğum tarihi) girişi."""

    def __init__(self, db):
        super().__init__()
        self.db = db
        self.user = None
        self.setWindowTitle("Yurt Yönetim Sistemi - Giriş")
        self.setFixedWidth(420)
        lay = QVBoxLayout(self)
        lay.setContentsMargins(32, 28, 32, 26)
        lay.setSpacing(6)

        head = QHBoxLayout()
        head.setSpacing(12)
        head.addWidget(IconChip("building", "info", 44))
        col = QVBoxLayout()
        col.setSpacing(0)
        col.addWidget(label("Yurt Yönetim Sistemi", "dialogTitle"))
        col.addWidget(label("Devam etmek için giriş yapın", "muted"))
        head.addLayout(col, 1)
        lay.addLayout(head)
        lay.addSpacing(10)

        self.tabs = QTabWidget()
        self.k_adi, self.sifre = QLineEdit(), QLineEdit()
        self.sifre.setEchoMode(QLineEdit.Password)
        self.tabs.addTab(self._tab([("Kullanıcı adı", self.k_adi), ("Şifre", self.sifre)]), "Yönetici")
        self.tc, self.dogum = QLineEdit(), QLineEdit()
        self.tc.setMaxLength(11)
        self.tc.setPlaceholderText("11 haneli T.C. kimlik no")
        self.dogum.setPlaceholderText("GG.AA.YYYY")
        self.tabs.addTab(self._tab([("T.C. kimlik no", self.tc), ("Doğum tarihi", self.dogum)]), "Öğrenci")
        self.tabs.currentChanged.connect(self._tab_changed)
        lay.addWidget(self.tabs)

        self.error = label("", "formError", wrap=True)
        self.error.hide()
        lay.addWidget(self.error)
        lay.addSpacing(8)
        bar = QHBoxLayout()
        bar.addWidget(button("Kapat", self.reject))
        bar.addStretch()
        ok = button("Giriş Yap", self._login, "primary")
        ok.setDefault(True)
        bar.addWidget(ok)
        lay.addLayout(bar)
        self.k_adi.setFocus()

    def _tab(self, fields):
        w = QWidget()
        v = QVBoxLayout(w)
        v.setContentsMargins(0, 12, 0, 0)
        v.setSpacing(4)
        for text, edit in fields:
            v.addWidget(label(text, "fieldLabel"))
            edit.setMinimumHeight(36)
            v.addWidget(edit)
            v.addSpacing(6)
        return w

    def _tab_changed(self, i):
        self.error.hide()
        (self.k_adi if i == 0 else self.tc).setFocus()

    def _login(self):
        try:
            if self.tabs.currentIndex() == 0:
                if not self.k_adi.text().strip() or not self.sifre.text():
                    raise ValueError("Kullanıcı adı ve şifre giriniz.")
                res, _ = self.db.proc("sp_YoneticiGiris", KullaniciAdi=self.k_adi.text().strip(), Sifre=self.sifre.text())
                r = res[0][1][0]
                self.user = {"rol": "admin", "id": r[0], "ad": r[2]}
            else:
                tc = self.tc.text().strip()
                if len(tc) != 11 or not tc.isdigit():
                    raise ValueError("T.C. kimlik numarası 11 haneli ve yalnız rakam olmalıdır.")
                dogum = parse_date(self.dogum.text().strip(), "Doğum tarihi")
                res, _ = self.db.proc("sp_OgrenciGiris", TCKimlikNo=tc, DogumTarihi=dogum)
                r = res[0][1][0]
                self.user = {"rol": "ogrenci", "id": r[0], "ad": r[1]}
        except (ValueError, DBError) as e:
            self.error.setText(str(e))
            self.error.show()
            self.sifre.clear()
            return
        self.accept()

    def keyPressEvent(self, e):
        if e.key() in (Qt.Key_Return, Qt.Key_Enter):
            self._login()
        else:
            super().keyPressEvent(e)
