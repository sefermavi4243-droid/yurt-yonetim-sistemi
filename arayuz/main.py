import sys
import tempfile
from pathlib import Path

from PySide6.QtCore import Qt, QTimer
from PySide6.QtGui import QFont, QGuiApplication
from PySide6.QtWidgets import (QApplication, QButtonGroup, QDialog, QFrame, QHBoxLayout, QLabel, QMainWindow,
                               QPushButton, QStackedWidget, QVBoxLayout, QWidget)

from db import Database, DBError
from ui import theme as T
from ui.login import LoginDialog
from ui.pages import PAGES
from ui.student_pages import STUDENT_PAGES
from ui.widgets import IconChip, MessageDialog, Toast, button, label

APP_TITLE = "Yurt Yönetim Sistemi"


class MainWindow(QMainWindow):
    def __init__(self, db, user):
        super().__init__()
        self.db = db
        self.user = user
        self.page_list = PAGES if user["rol"] == "admin" else STUDENT_PAGES
        self.logged_out = False
        self.setWindowTitle(APP_TITLE)
        root = QWidget()
        self.setCentralWidget(root)
        lay = QHBoxLayout(root)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(0)
        lay.addWidget(self._sidebar())
        self.stack = QStackedWidget()
        self.stack.setObjectName("content")
        lay.addWidget(self.stack, 1)
        self.pages = {}
        self.toast_w = Toast(root)
        self.show_page(self.page_list[0][1])

    # Kenar menü
    def _sidebar(self):
        side = QFrame()
        side.setObjectName("sidebar")
        side.setFixedWidth(244)
        v = QVBoxLayout(side)
        v.setContentsMargins(14, 20, 14, 16)
        v.setSpacing(2)
        brand = QHBoxLayout()
        brand.setSpacing(10)
        brand.addWidget(IconChip("building", "info", 40))
        col = QVBoxLayout()
        col.setSpacing(0)
        col.addWidget(label("Yurt Yönetim", "brandTitle"))
        col.addWidget(label("Yönetim paneli" if self.user["rol"] == "admin" else "Öğrenci paneli", "brandSub"))
        brand.addLayout(col)
        brand.addStretch()
        v.addLayout(brand)
        v.addSpacing(8)
        self.group = QButtonGroup(self)
        self.group.setExclusive(True)
        self.nav = {}
        for grp, name, ic, _ in self.page_list:
            if grp:
                v.addWidget(label(grp, "navGroup"))
            b = QPushButton(name)
            b.setObjectName("nav")
            b.setCheckable(True)
            b.setCursor(Qt.PointingHandCursor)
            b.setIcon(T.icon(ic, "#667085", T.PRIMARY))
            b.clicked.connect(lambda _=False, n=name: self.show_page(n))
            self.group.addButton(b)
            v.addWidget(b)
            self.nav[name] = b
        v.addStretch()
        who = QHBoxLayout()
        who.setContentsMargins(4, 0, 0, 6)
        col = QVBoxLayout()
        col.setSpacing(0)
        col.addWidget(label(self.user["ad"], "detailVal"))
        col.addWidget(label("Yönetici" if self.user["rol"] == "admin" else "Öğrenci", "dbStatusText"))
        who.addLayout(col, 1)
        who.addWidget(button("Çıkış", self.logout, "secondary", "logout", "Oturumu kapat"))
        v.addLayout(who)
        st = QFrame()
        st.setObjectName("dbStatus")
        h = QHBoxLayout(st)
        h.setContentsMargins(12, 10, 12, 10)
        dot = QLabel()
        dot.setFixedSize(8, 8)
        dot.setStyleSheet("background:#12b76a; border-radius:4px;")
        h.addWidget(dot)
        c = QVBoxLayout()
        c.setSpacing(0)
        c.addWidget(label("SQL Server bağlı", "detailVal"))
        c.addWidget(label("YurtYonetimDB", "dbStatusText"))
        h.addLayout(c, 1)
        v.addWidget(st)
        return side

    def logout(self):
        self.logged_out = True
        self.close()

    def show_page(self, name):
        cls = next(p[3] for p in self.page_list if p[1] == name)
        if name not in self.pages:
            page = cls(self)
            self.pages[name] = page
            self.stack.addWidget(page)
        page = self.pages[name]
        self.stack.setCurrentWidget(page)
        self.nav[name].setChecked(True)
        try:
            page.refresh()
        except DBError as e:
            self.message("Veritabanı hatası", str(e), "danger")

    # Bildirimler
    def toast(self, text, kind="success"):
        self.toast_w.show_text(text, kind)

    def message(self, title, text, kind="info"):
        MessageDialog(self, title, text, kind).exec()

    def resizeEvent(self, e):
        super().resizeEvent(e)
        if self.toast_w.isVisible():
            p = self.toast_w.parentWidget()
            self.toast_w.move(p.width() - self.toast_w.width() - 24, p.height() - self.toast_w.height() - 24)

    # Rapor için ekran görüntüleri
    def take_screenshots(self, outdir):
        out = Path(outdir)
        out.mkdir(parents=True, exist_ok=True)
        names = [p[1] for p in self.page_list]

        def step(i=0):
            if i >= len(names):
                QApplication.quit()
                return
            self.show_page(names[i])
            QTimer.singleShot(700, lambda: grab(i))

        def grab(i):
            self.grab().save(str(out / f"ekran_{i + 1:02d}.png"))
            step(i + 1)

        QTimer.singleShot(800, step)


def main():
    QGuiApplication.setHighDpiScaleFactorRoundingPolicy(Qt.HighDpiScaleFactorRoundingPolicy.PassThrough)
    app = QApplication(sys.argv)
    app.setApplicationName(APP_TITLE)
    app.setFont(QFont("Segoe UI", 10))
    arrow = Path(tempfile.gettempdir()) / "yurt_chevron.png"
    _chevron(arrow)
    app.setStyleSheet(T.QSS.replace("__ARROW__", arrow.as_posix()))
    try:
        db = Database()
    except Exception as e:  # bağlantı kurulamadı
        MessageDialog(None, "Bağlantı hatası", f"SQL Server'a bağlanılamadı.\n\n{e}\n\n"
                      "sql klasöründeki betiklerin çalıştırıldığından emin olun.", "danger").exec()
        sys.exit(1)
    screenshots = len(sys.argv) > 2 and sys.argv[1] == "--screenshots"
    while True:
        if screenshots:
            user = {"rol": "admin", "id": 0, "ad": "Yurt Müdürü"}
        else:
            login = LoginDialog(db)
            if login.exec() != QDialog.Accepted:
                break
            user = login.user
        win = MainWindow(db, user)
        scr = app.primaryScreen().availableGeometry()
        w, h = min(1440, scr.width() - 40), min(880, scr.height() - 40)
        win.resize(w, h)
        win.move(scr.x() + (scr.width() - w) // 2, scr.y() + (scr.height() - h) // 2)
        win.setMinimumSize(min(1180, w), min(680, h))
        win.show()
        if screenshots:
            win.take_screenshots(sys.argv[2])
        app.exec()
        if not win.logged_out:
            break
    sys.exit(0)


def _chevron(path):
    """Açılır liste oku için küçük PNG üretir (QSS url() dosya ister)."""
    from PySide6.QtCore import QByteArray, QRectF
    from PySide6.QtGui import QPainter, QPixmap
    from PySide6.QtSvg import QSvgRenderer
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#667085" '
           'stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>')
    pm = QPixmap(48, 48)
    pm.fill(Qt.transparent)
    p = QPainter(pm)
    QSvgRenderer(QByteArray(svg.encode())).render(p, QRectF(0, 0, 48, 48))
    p.end()
    pm.save(str(path))


if __name__ == "__main__":
    main()
