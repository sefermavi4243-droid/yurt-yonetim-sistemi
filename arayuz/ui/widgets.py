import datetime as dt
import re

from PySide6.QtCore import (QAbstractTableModel, QDate, QEasingCurve, QModelIndex, QPropertyAnimation, QRectF,
                            QSortFilterProxyModel, Qt, QTimer)
from PySide6.QtGui import QColor, QFont, QFontMetrics, QPainter, QPainterPath, QPen
from PySide6.QtWidgets import (QAbstractItemView, QComboBox, QCompleter, QDateEdit, QDialog, QFrame,
                               QGraphicsOpacityEffect, QGridLayout, QHBoxLayout, QHeaderView, QLabel, QLineEdit,
                               QPushButton, QSizePolicy, QStyle, QStyledItemDelegate, QStyleOptionViewItem,
                               QTableView, QVBoxLayout, QWidget)

from db import DBError

from . import theme as T

# Biçimlendirme yardımcıları
def fmt(v):
    if v is None:
        return ""
    if isinstance(v, bool):
        return "Evet" if v else "Hayır"
    if isinstance(v, float) or hasattr(v, "quantize"):
        return f"{v:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")
    if isinstance(v, dt.datetime):
        return v.strftime("%d.%m.%Y %H:%M")
    if isinstance(v, dt.date):
        return v.strftime("%d.%m.%Y")
    return str(v)


def money(v):
    return f"{fmt(v)} ₺"


def parse_date(text, field="Tarih"):
    text = (text or "").strip()
    for f in ("%d.%m.%Y", "%Y-%m-%d"):
        try:
            return dt.datetime.strptime(text, f).date()
        except ValueError:
            pass
    raise ValueError(f"{field} GG.AA.YYYY biçiminde olmalıdır.")


def parse_money(text, field="Tutar"):
    t = (text or "").replace("₺", "").strip().replace(" ", "")
    if "," in t:
        t = t.replace(".", "").replace(",", ".")
    try:
        return round(float(t), 2)
    except ValueError:
        raise ValueError(f"{field} sayısal olmalıdır.") from None


def id_of(value):
    """'12 - Ahmet YILMAZ' -> 12"""
    if not value or " - " not in value:
        return None
    try:
        return int(value.split(" - ")[0])
    except ValueError:
        return None


WORD_MAP = {
    "Universite": "Üniversite", "Bolum": "Bölüm", "Adi": "Adı", "Sayisi": "Sayısı", "Baslangic": "Başlangıç",
    "Odeme": "Ödeme", "Odenen": "Ödenen", "Ogrenci": "Öğrenci", "Donem": "Dönem", "Gorev": "Görev",
    "Oncelik": "Öncelik", "Orani": "Oranı", "Bos": "Boş", "Ucret": "Ücret", "Aylik": "Aylık", "Sinif": "Sınıf",
    "Duzeyi": "Düzeyi", "Gun": "Gün", "Kisi": "Kişi", "Izin": "İzin", "Sayi": "Sayı", "Giris": "Giriş",
    "Cikis": "Çıkış", "Ayrilis": "Ayrılış", "Maas": "Maaş", "Tutari": "Tutarı", "Zamani": "Zamanı",
    "Ilk": "İlk", "Yontemi": "Yöntemi", "Kayit": "Kayıt", "Islem": "İşlem", "Aciklama": "Açıklama",
    "Odenmemis": "Ödenmemiş", "Gecikmis": "Gecikmiş", "Yuzde": "Yüzde", "Yuzdesi": "Yüzdesi", "Musait": "Müsait",
    "Tanimi": "Tanımı", "Arizali": "Arızalı", "Gecikme (gün)": "Gecikme", "Borc": "Borç", "Tahsilat": "Tahsilat",
}


def pretty(col):
    """'UniversiteAdi' -> 'Üniversite Adı' (yalnızca başlık metni)."""
    if col in WORD_MAP:
        return WORD_MAP[col]
    if " " in col or not re.search(r"[a-zçğıöşü][A-ZÇĞİÖŞÜ]", col):
        return col
    parts = re.findall(r"[A-ZÇĞİÖŞÜ]{2,}(?![a-zçğıöşü])|[A-ZÇĞİÖŞÜ][a-zçğıöşü]*|[a-zçğıöşü]+|\d+", col)
    return " ".join(WORD_MAP.get(w, w) for w in parts)


def is_number(v):
    return (isinstance(v, (int, float)) and not isinstance(v, bool)) or hasattr(v, "quantize")


# Küçük yapı taşları
def button(text, slot=None, kind="secondary", icon_name=None, tip=None):
    b = QPushButton(text)
    b.setProperty("kind", kind)
    b.setCursor(Qt.PointingHandCursor)
    if icon_name:
        color = "#ffffff" if kind in ("primary", "dangerSolid", "success") else (
            "#b42318" if kind == "danger" else "#344054")
        b.setIcon(T.icon(icon_name, color, size=16))
    if slot:
        b.clicked.connect(slot)
    if tip:
        b.setToolTip(tip)
    return b


def label(text="", name=None, wrap=False):
    lb = QLabel(text)
    if name:
        lb.setObjectName(name)
    lb.setWordWrap(wrap)
    return lb


class Card(QFrame):
    def __init__(self, title=None, subtitle=None, parent=None, pad=18):
        super().__init__(parent)
        self.setObjectName("card")
        self.lay = QVBoxLayout(self)
        self.lay.setContentsMargins(pad, pad - 2, pad, pad)
        self.lay.setSpacing(10)
        if title:
            head = QHBoxLayout()
            col = QVBoxLayout()
            col.setSpacing(0)
            col.addWidget(label(title, "sectionTitle"))
            if subtitle:
                col.addWidget(label(subtitle, "sectionSub"))
            head.addLayout(col)
            head.addStretch()
            self.head = head
            self.lay.addLayout(head)


class IconChip(QLabel):
    """Yumuşak renkli kare zemin üzerinde ikon."""

    def __init__(self, name, kind="info", size=38):
        super().__init__()
        bg, fg = T.KINDS[kind]
        self.setFixedSize(size, size)
        self.setAlignment(Qt.AlignCenter)
        self.setPixmap(T.pixmap(name, fg, int(size * 0.5)))
        self.setStyleSheet(f"background:{bg}; border-radius:{size // 4}px;")


class Badge(QLabel):
    def __init__(self, text="", kind=None):
        super().__init__()
        self.set(text, kind)

    def set(self, text, kind=None):
        kind = kind or T.STATUS_KIND.get(text, "gray")
        bg, fg = T.KINDS[kind]
        self.setText(text)
        self.setStyleSheet(f"background:{bg}; color:{fg}; border-radius:10px; padding:3px 10px; "
                           f"font-size:9pt; font-weight:600;")
        self.setVisible(bool(text))


class SearchBox(QLineEdit):
    def __init__(self, placeholder="Ara...", width=260):
        super().__init__()
        self.setPlaceholderText(placeholder)
        self.setProperty("search", True)
        self.setFixedWidth(width)
        self.setClearButtonEnabled(True)
        ic = QLabel(self)
        ic.setPixmap(T.pixmap("search", T.SUBTLE, 16))
        ic.move(11, 9)
        ic.setAttribute(Qt.WA_TransparentForMouseEvents)


class Combo(QComboBox):
    """Uzun listelerde yazarak arama yapılabilen açılır liste."""

    def __init__(self, items=(), width=None, searchable=False):
        super().__init__()
        self.setCursor(Qt.PointingHandCursor)
        self.setMaxVisibleItems(14)
        if searchable:
            self.setEditable(True)
            self.setInsertPolicy(QComboBox.NoInsert)
            comp = self.completer()
            comp.setFilterMode(Qt.MatchContains)
            comp.setCompletionMode(QCompleter.PopupCompletion)
            comp.setCaseSensitivity(Qt.CaseInsensitive)
            comp.popup().setStyleSheet(
                "QListView{background:white;border:1px solid #e6e8ec;padding:4px;outline:none;}"
                "QListView::item{min-height:26px;padding:0 6px;}"
                "QListView::item:selected{background:#eef2ff;color:#101828;}")
        if width:
            self.setFixedWidth(width)
        self.set_items(items)

    def set_items(self, items, keep=True):
        cur = self.value()
        self.blockSignals(True)
        self.clear()
        self.addItems(list(items))
        if keep and cur in items:
            self.setCurrentText(cur)
        elif items:
            self.setCurrentIndex(0)
        self.blockSignals(False)

    def value(self):
        t = self.currentText()
        if self.isEditable() and self.findText(t) < 0:
            return ""
        return t


class DateEdit(QDateEdit):
    def __init__(self, value=None, width=150):
        super().__init__()
        self.setCalendarPopup(True)
        self.setDisplayFormat("dd.MM.yyyy")
        self.setFixedWidth(width)
        self.set(value)

    def set(self, value):
        if isinstance(value, dt.date):
            self.setDate(QDate(value.year, value.month, value.day))
        elif isinstance(value, str) and value:
            d = parse_date(value)
            self.setDate(QDate(d.year, d.month, d.day))
        else:
            self.setDate(QDate.currentDate())

    def value(self):
        return self.date().toString("dd.MM.yyyy")


# Tablo
class TableModel(QAbstractTableModel):
    def __init__(self):
        super().__init__()
        self.cols, self.rows, self.numeric, self.alert, self.muted = [], [], set(), set(), set()

    def set_data(self, cols, rows, alert=(), muted=None):
        self.beginResetModel()
        self.cols, self.rows = list(cols), list(rows)
        self.numeric = set()
        for i in range(len(self.cols)):
            v = next((r[i] for r in self.rows if r[i] is not None), None)
            if is_number(v):
                self.numeric.add(i)
        self.alert = {self.cols.index(c) for c in alert if c in self.cols}
        self.muted = {n for n, r in enumerate(self.rows) if muted and muted(dict(zip(self.cols, r)))}
        self.endResetModel()

    def rowCount(self, parent=QModelIndex()):
        return 0 if parent.isValid() else len(self.rows)

    def columnCount(self, parent=QModelIndex()):
        return 0 if parent.isValid() else len(self.cols)

    def data(self, index, role=Qt.DisplayRole):
        r, c = index.row(), index.column()
        v = self.rows[r][c]
        if role == Qt.DisplayRole:
            return fmt(v)
        if role == Qt.UserRole:  # sıralama anahtarı
            if v is None:
                return ""
            if is_number(v):
                return float(v)
            if isinstance(v, (dt.date, dt.datetime)):
                return v.isoformat()
            return str(v)
        if role == Qt.TextAlignmentRole:
            return int((Qt.AlignRight if c in self.numeric else Qt.AlignLeft) | Qt.AlignVCenter)
        if role == Qt.ForegroundRole:
            if c in self.alert and is_number(v) and v > 0:
                return QColor("#d92d20")
            if r in self.muted:
                return QColor(T.SUBTLE)
        if role == Qt.FontRole and c in self.alert and is_number(v) and v > 0:
            f = QFont()
            f.setWeight(QFont.DemiBold)
            return f
        return None

    def headerData(self, section, orientation, role=Qt.DisplayRole):
        if orientation != Qt.Horizontal:
            return None
        if role == Qt.DisplayRole:
            return pretty(self.cols[section])
        if role == Qt.TextAlignmentRole:
            return int((Qt.AlignRight if section in self.numeric else Qt.AlignLeft) | Qt.AlignVCenter)
        return None


class BadgeDelegate(QStyledItemDelegate):
    """Durum sütunlarını renkli rozet olarak çizer."""

    def __init__(self, view, model):
        super().__init__(view)
        self.model = model
        self.font = QFont("Segoe UI", 9)
        self.font.setWeight(QFont.DemiBold)
        self.fm = QFontMetrics(self.font)

    def paint(self, painter, option, index):
        src = index.model().mapToSource(index) if hasattr(index.model(), "mapToSource") else index
        col = self.model.cols[src.column()]
        text = index.data()
        if col not in T.BADGE_COLUMNS or not text or text not in T.STATUS_KIND:
            return super().paint(painter, option, index)
        opt = QStyleOptionViewItem(option)
        self.initStyleOption(opt, index)
        opt.text = ""
        style = opt.widget.style() if opt.widget else None
        style.drawControl(QStyle.CE_ItemViewItem, opt, painter, opt.widget)
        bg, fg = T.KINDS[T.STATUS_KIND[text]]
        w, h = self.fm.horizontalAdvance(text) + 30, 22
        x = option.rect.x() + 10
        y = option.rect.center().y() - h / 2 + 1
        painter.save()
        painter.setRenderHint(QPainter.Antialiasing)
        painter.setPen(Qt.NoPen)
        painter.setBrush(QColor(bg))
        painter.drawRoundedRect(QRectF(x, y, w, h), 11, 11)
        painter.setBrush(QColor(fg))
        painter.drawEllipse(QRectF(x + 9, y + h / 2 - 3, 6, 6))
        painter.setPen(QColor(fg))
        painter.setFont(self.font)
        painter.drawText(QRectF(x + 20, y, w - 28, h), Qt.AlignCenter, text)
        painter.restore()

    def sizeHint(self, option, index):
        s = super().sizeHint(option, index)
        text = index.data() or ""
        s.setWidth(max(s.width(), self.fm.horizontalAdvance(text) + 60))
        return s


class DataTable(QFrame):
    """Kart içinde, sıralanabilir, rozetli tablo."""

    def __init__(self, title=None, subtitle=None, card=True, empty_text="Kayıt bulunamadı"):
        super().__init__()
        if card:
            self.setObjectName("card")
        lay = QVBoxLayout(self)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(0)
        self.head = None
        if title:
            self.head = QHBoxLayout()
            self.head.setContentsMargins(18, 14, 14, 10)
            col = QVBoxLayout()
            col.setSpacing(0)
            col.addWidget(label(title, "sectionTitle"))
            if subtitle:
                col.addWidget(label(subtitle, "sectionSub"))
            self.head.addLayout(col)
            self.head.addStretch()
            self.count_badge = Badge("", "gray")
            self.head.addWidget(self.count_badge)
            lay.addLayout(self.head)
        self.model = TableModel()
        self.proxy = QSortFilterProxyModel()
        self.proxy.setSourceModel(self.model)
        self.proxy.setSortRole(Qt.UserRole)
        self.view = QTableView()
        self.view.setModel(self.proxy)
        self.view.setItemDelegate(BadgeDelegate(self.view, self.model))
        self.view.setSelectionBehavior(QAbstractItemView.SelectRows)
        self.view.setSelectionMode(QAbstractItemView.SingleSelection)
        self.view.setEditTriggers(QAbstractItemView.NoEditTriggers)
        self.view.setAlternatingRowColors(True)
        self.view.setShowGrid(False)
        self.view.setSortingEnabled(True)
        self.view.setWordWrap(False)
        self.view.setTextElideMode(Qt.ElideRight)
        self.view.setFocusPolicy(Qt.NoFocus)
        self.view.setHorizontalScrollMode(QAbstractItemView.ScrollPerPixel)
        self.view.setVerticalScrollMode(QAbstractItemView.ScrollPerPixel)
        self.view.verticalHeader().setVisible(False)
        self.view.verticalHeader().setDefaultSectionSize(38)
        hh = self.view.horizontalHeader()
        hh.setHighlightSections(False)
        hh.setSectionResizeMode(QHeaderView.Interactive)
        hh.setSortIndicatorShown(False)
        hh.setMinimumSectionSize(40)
        self.view.setFrameShape(QFrame.NoFrame)
        if card:
            self.view.setStyleSheet("QTableView{border-bottom-left-radius:12px;border-bottom-right-radius:12px;}")
        lay.addWidget(self.view)
        self.empty = label(empty_text, "muted")
        self.empty.setAlignment(Qt.AlignCenter)
        self.empty.setParent(self.view.viewport())
        self.empty.hide()
        self._natural, self._min, self.shown = [], [], []
        self._fitting = False
        self.view.viewport().installEventFilter(self)
        self.fm = QFontMetrics(QFont("Segoe UI", 10))
        self.hfm = QFontMetrics(QFont("Segoe UI", 9, QFont.DemiBold))

    # -- veri
    def load(self, cols, rows, hidden=(), alert=(), muted=None, widths=None):
        sel = self.selected()
        self.view.setSortingEnabled(False)
        self.model.set_data(cols, rows, alert, muted)
        self.proxy.sort(-1)
        self.shown = [c for c in self.model.cols if c not in hidden]
        for i, c in enumerate(self.model.cols):
            self.view.setColumnHidden(i, c in hidden)
        self._measure(widths or {})
        self.view.horizontalHeader().setSortIndicator(-1, Qt.AscendingOrder)
        self.view.setSortingEnabled(True)
        self.view.horizontalHeader().setSortIndicatorShown(False)
        self.empty.setVisible(not rows)
        if self.head:
            self.count_badge.set(f"{len(rows)} kayıt", "gray")
        self._fit()
        if sel and "ID" in sel:
            self.select_where(lambda r: r.get("ID") == sel["ID"])

    def _measure(self, widths):
        self._natural, self._min = [], []
        cols = self.model.cols
        for c in self.shown:
            i = cols.index(c)
            head = pretty(c)
            hw = self.hfm.horizontalAdvance(head) + 30
            if c in widths:
                w = widths[c]
                mn = w
            else:
                cell = max((self.fm.horizontalAdvance(fmt(r[i])) for r in self.model.rows[:150]), default=0)
                extra = 58 if c in T.BADGE_COLUMNS else 26
                w = min(max(cell + extra, hw), 360)
                mn = w if w <= 130 else max(hw, 120)
            self._natural.append(w)
            self._min.append(mn)

    def _fit(self):
        if self._fitting or not self.shown:
            return
        self._fitting = True
        try:
            avail = self.view.viewport().width()
            nat, mn = self._natural, self._min
            total = sum(nat)
            if total <= avail:
                extra = avail - total
                ws = [w + extra * w // total for w in nat]
                ws[-1] += avail - sum(ws)
            else:
                slack = [n - m for n, m in zip(nat, mn)]
                need, room = total - avail, sum(slack)
                if room >= need and room:
                    ws = [n - s * need // room for n, s in zip(nat, slack)]
                    ws[-1] += avail - sum(ws)
                else:
                    ws = list(mn)
            cols = self.model.cols
            for c, w in zip(self.shown, ws):
                self.view.setColumnWidth(cols.index(c), max(w, 40))
            self.empty.resize(self.view.viewport().size())
        finally:
            self._fitting = False

    def eventFilter(self, obj, ev):
        if ev.type() == ev.Type.Resize:
            QTimer.singleShot(0, self._fit)
        return False

    # -- seçim
    def _src_row(self, proxy_index):
        return self.proxy.mapToSource(proxy_index).row()

    def selected(self):
        idx = self.view.selectionModel().selectedRows() if self.view.selectionModel() else []
        if not idx:
            return None
        r = self._src_row(idx[0])
        return dict(zip(self.model.cols, self.model.rows[r]))

    def select_first(self):
        if self.proxy.rowCount():
            self.view.selectRow(0)

    def select_where(self, pred):
        for pr in range(self.proxy.rowCount()):
            r = self._src_row(self.proxy.index(pr, 0))
            if pred(dict(zip(self.model.cols, self.model.rows[r]))):
                self.view.selectRow(pr)
                return

    def on_select(self, cb):
        self.view.selectionModel().selectionChanged.connect(lambda *_: cb(self.selected()))

    def on_double(self, cb):
        self.view.doubleClicked.connect(lambda *_: cb(self.selected()))

    def row_count(self):
        return len(self.model.rows)


# Diyaloglar
class MessageDialog(QDialog):
    def __init__(self, parent, title, text, kind="info", confirm=False, ok_text="Tamam", danger=False):
        super().__init__(parent)
        self.setWindowTitle(title)
        self.setMinimumWidth(420)
        self.setMaximumWidth(520)
        lay = QVBoxLayout(self)
        lay.setContentsMargins(24, 22, 24, 20)
        lay.setSpacing(14)
        row = QHBoxLayout()
        row.setSpacing(14)
        ic = {"info": "info", "success": "check", "warning": "alert", "danger": "alert"}[kind]
        chip = IconChip(ic, {"info": "info", "success": "success", "warning": "warning", "danger": "danger"}[kind], 44)
        row.addWidget(chip, 0, Qt.AlignTop)
        col = QVBoxLayout()
        col.setSpacing(4)
        col.addWidget(label(title, "dialogTitle"))
        t = label(text, "muted", wrap=True)
        t.setTextInteractionFlags(Qt.TextSelectableByMouse)
        col.addWidget(t)
        row.addLayout(col, 1)
        lay.addLayout(row)
        bar = QHBoxLayout()
        bar.addStretch()
        if confirm:
            bar.addWidget(button("Vazgeç", self.reject))
        bar.addWidget(button(ok_text, self.accept, "dangerSolid" if danger else "primary"))
        lay.addLayout(bar)


def show_message(parent, title, text, kind="info"):
    MessageDialog(parent, title, text, kind).exec()


def ask(parent, title, text, ok_text="Evet", danger=False):
    return MessageDialog(parent, title, text, "warning" if danger else "info", True, ok_text, danger).exec() == QDialog.Accepted


class FormDialog(QDialog):
    """Alan listesinden form oluşturur.

    fields: [(anahtar, etiket, tür, seçenek/varsayılan)]  tür: entry | combo | search | date
    on_submit(values) ValueError / DBError fırlatırsa hata formun üstünde gösterilir.
    """

    def __init__(self, parent, title, fields, on_submit, initial=None, subtitle=None, ok_text="Kaydet", columns=None):
        super().__init__(parent)
        self.setWindowTitle(title)
        self.on_submit = on_submit
        self.widgets = {}
        initial = initial or {}
        columns = columns or (2 if len(fields) > 6 else 1)
        self.setMinimumWidth(640 if columns == 2 else 440)
        lay = QVBoxLayout(self)
        lay.setContentsMargins(26, 22, 26, 22)
        lay.setSpacing(6)
        lay.addWidget(label(title, "dialogTitle"))
        if subtitle:
            lay.addWidget(label(subtitle, "muted", wrap=True))
        self.error = label("", "formError", wrap=True)
        self.error.hide()
        lay.addSpacing(6)
        lay.addWidget(self.error)
        grid = QGridLayout()
        grid.setHorizontalSpacing(16)
        grid.setVerticalSpacing(4)
        for n, (key, text, kind, opt) in enumerate(fields):
            r, c = (n // columns) * 2, n % columns
            grid.addWidget(label(text, "fieldLabel"), r, c)
            val = initial.get(key)
            if kind in ("combo", "search"):
                w = Combo(opt, searchable=(kind == "search" or len(opt) > 12))
                if val:
                    w.setCurrentText(str(val))
            elif kind == "date":
                w = DateEdit(val or (opt if opt else None), width=10)
                w.setMinimumWidth(150)
                w.setMaximumWidth(16777215)
            else:
                w = QLineEdit()
                if val is None:
                    val = opt if isinstance(opt, str) else ""
                w.setText(str(val))
            grid.addWidget(w, r + 1, c)
            grid.setRowMinimumHeight(r + 1, 40)
            self.widgets[key] = w
            if n == 0:
                w.setFocus()
        lay.addLayout(grid)
        lay.addSpacing(14)
        bar = QHBoxLayout()
        bar.addStretch()
        bar.addWidget(button("Vazgeç", self.reject))
        ok = button(ok_text, self._ok, "primary")
        ok.setDefault(True)
        bar.addWidget(ok)
        lay.addLayout(bar)

    def values(self):
        out = {}
        for k, w in self.widgets.items():
            if isinstance(w, (Combo, DateEdit)):
                out[k] = w.value()
            else:
                out[k] = w.text().strip()
        return out

    def _ok(self):
        try:
            if self.on_submit(self.values()) is not False:
                self.accept()
        except (ValueError, DBError) as e:
            self.error.setText(str(e))
            self.error.show()
            self.adjustSize()


# Bildirim (toast)
class Toast(QFrame):
    def __init__(self, parent):
        super().__init__(parent)
        self.setObjectName("toast")
        lay = QHBoxLayout(self)
        lay.setContentsMargins(14, 12, 18, 12)
        lay.setSpacing(10)
        self.ic = QLabel()
        self.text = QLabel()
        self.text.setWordWrap(True)
        self.text.setMaximumWidth(380)
        lay.addWidget(self.ic, 0, Qt.AlignTop)
        lay.addWidget(self.text, 1)
        self.effect = QGraphicsOpacityEffect(self)
        self.setGraphicsEffect(self.effect)
        self.anim = QPropertyAnimation(self.effect, b"opacity", self)
        self.anim.setDuration(220)
        self.anim.setEasingCurve(QEasingCurve.OutCubic)
        self.timer = QTimer(self, singleShot=True, timeout=self._fade)
        self.hide()

    def show_text(self, text, kind="success"):
        bg, fg = T.KINDS[kind]
        self.setStyleSheet(f"#toast{{background:white;border:1px solid #e6e8ec;border-left:4px solid {fg};"
                           f"border-radius:10px;}} QLabel{{color:#101828;font-weight:500;}}")
        self.ic.setPixmap(T.pixmap("check" if kind == "success" else "info", fg, 18))
        self.text.setText(text)
        self.adjustSize()
        p = self.parentWidget()
        self.move(p.width() - self.width() - 24, p.height() - self.height() - 24)
        self.raise_()
        self.show()
        self.anim.stop()
        self.anim.setStartValue(0.0)
        self.anim.setEndValue(1.0)
        self.anim.start()
        self.timer.start(3600)

    def _fade(self):
        self.anim.stop()
        self.anim.setStartValue(1.0)
        self.anim.setEndValue(0.0)
        self.anim.finished.connect(self._done)
        self.anim.start()

    def _done(self):
        try:
            self.anim.finished.disconnect(self._done)
        except RuntimeError:
            pass
        if self.effect.opacity() < 0.05:
            self.hide()


# Gösterge paneli bileşenleri
class KpiCard(QFrame):
    def __init__(self, title, icon_name, kind="info"):
        super().__init__()
        self.setObjectName("card")
        lay = QHBoxLayout(self)
        lay.setContentsMargins(16, 14, 16, 14)
        lay.setSpacing(12)
        lay.addWidget(IconChip(icon_name, kind, 40), 0, Qt.AlignTop)
        col = QVBoxLayout()
        col.setSpacing(0)
        col.addWidget(label(title, "kpiLabel"))
        self.value = label("-", "kpiValue")
        col.addWidget(self.value)
        self.hint = label("", "kpiHint")
        col.addWidget(self.hint)
        lay.addLayout(col, 1)

    def set(self, value, hint=""):
        self.value.setText(str(value))
        self.hint.setText(hint)
        self.hint.setVisible(bool(hint))


class OccupancyBars(QWidget):
    """Blok başına doluluk çubukları."""

    def __init__(self):
        super().__init__()
        self.items = []
        self.setMinimumHeight(150)

    def set_items(self, items):  # [(başlık, alt, dolu, arızalı, toplam)]
        self.items = items
        self.setMinimumHeight(len(items) * 62 + 30)
        self.update()

    def paintEvent(self, _):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        w = self.width()
        y = 4
        f_b = QFont("Segoe UI", 10, QFont.DemiBold)
        f_s = QFont("Segoe UI", 9)
        for title, sub, dolu, ariza, top in self.items:
            p.setFont(f_b)
            p.setPen(QColor(T.TEXT))
            p.drawText(QRectF(0, y, w / 2, 20), Qt.AlignLeft | Qt.AlignVCenter, title)
            p.setFont(f_s)
            p.setPen(QColor(T.MUTED))
            pct = 100 * dolu / top if top else 0
            p.drawText(QRectF(w / 2, y, w / 2, 20), Qt.AlignRight | Qt.AlignVCenter,
                       f"{dolu}/{top} yatak  •  %{pct:.0f}")
            by = y + 26
            track = QRectF(0, by, w, 10)
            p.setPen(Qt.NoPen)
            p.setBrush(QColor("#eef0f4"))
            p.drawRoundedRect(track, 5, 5)
            if top:
                p.setBrush(QColor(T.PRIMARY))
                p.drawRoundedRect(QRectF(0, by, max(10, w * dolu / top), 10), 5, 5)
                if ariza:
                    x0 = w * dolu / top
                    p.setBrush(QColor("#fdb022"))
                    p.drawRoundedRect(QRectF(x0 + 2, by, max(6, w * ariza / top - 2), 10), 5, 5)
            p.setFont(f_s)
            p.setPen(QColor(T.SUBTLE))
            p.drawText(QRectF(0, by + 12, w, 18), Qt.AlignLeft | Qt.AlignVCenter, sub)
            y += 62
        # açıklama
        p.setFont(f_s)
        lx = 0
        for col, txt in ((T.PRIMARY, "Dolu"), ("#fdb022", "Arızalı / bakımda"), ("#eef0f4", "Boş")):
            p.setPen(Qt.NoPen)
            p.setBrush(QColor(col))
            p.drawRoundedRect(QRectF(lx, y + 6, 10, 10), 3, 3)
            p.setPen(QColor(T.MUTED))
            tw = QFontMetrics(f_s).horizontalAdvance(txt)
            p.drawText(QRectF(lx + 16, y, tw + 4, 22), Qt.AlignLeft | Qt.AlignVCenter, txt)
            lx += tw + 36
        p.end()


class BarChart(QWidget):
    """İki serili sütun grafik (tahakkuk / tahsilat)."""

    def __init__(self):
        super().__init__()
        self.labels, self.a, self.b = [], [], []
        self.setMinimumHeight(220)

    def set_data(self, labels, a, b):
        self.labels, self.a, self.b = labels, [float(x) for x in a], [float(x) for x in b]
        self.update()

    def paintEvent(self, _):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        w, h = self.width(), self.height()
        f_s = QFont("Segoe UI", 8)
        p.setFont(f_s)
        # açıklama
        lx = w
        for col, txt in ((T.PRIMARY, "Tahsilat"), ("#c7d2fe", "Tahakkuk")):
            tw = QFontMetrics(f_s).horizontalAdvance(txt)
            lx -= tw + 30
            p.setPen(Qt.NoPen)
            p.setBrush(QColor(col))
            p.drawRoundedRect(QRectF(lx, 5, 10, 10), 3, 3)
            p.setPen(QColor(T.MUTED))
            p.drawText(QRectF(lx + 15, 0, tw + 6, 20), Qt.AlignLeft | Qt.AlignVCenter, txt)
        if not self.labels:
            p.end()
            return
        left, top, bottom = 44, 30, 26
        ch = h - top - bottom
        mx = max(self.a + self.b) or 1
        step = 10 ** (len(str(int(mx))) - 1)
        mx = (int(mx / step) + 1) * step
        p.setPen(QPen(QColor("#f0f1f4"), 1))
        for i in range(5):
            y = top + ch * i / 4
            p.drawLine(left, int(y), w, int(y))
            p.setPen(QColor(T.SUBTLE))
            v = mx * (4 - i) / 4
            p.drawText(QRectF(0, y - 8, left - 8, 16), Qt.AlignRight | Qt.AlignVCenter,
                       f"{v / 1000:.0f}B" if v >= 1000 else f"{v:.0f}")
            p.setPen(QPen(QColor("#f0f1f4"), 1))
        n = len(self.labels)
        gw = (w - left) / n
        bw = min(26, gw / 3.2)
        for i, lb in enumerate(self.labels):
            cx = left + gw * i + gw / 2
            for j, (vals, col) in enumerate(((self.a, "#c7d2fe"), (self.b, T.PRIMARY))):
                bh = ch * vals[i] / mx
                x = cx - bw - 2 if j == 0 else cx + 2
                path = QPainterPath()
                path.addRoundedRect(QRectF(x, top + ch - bh, bw, bh), 4, 4)
                p.fillPath(path, QColor(col))
            p.setPen(QColor(T.MUTED))
            p.drawText(QRectF(cx - gw / 2, h - bottom + 4, gw, 18), Qt.AlignCenter, lb)
        p.end()


class StatPill(QFrame):
    def __init__(self, title, kind="gray"):
        super().__init__()
        self.setObjectName("statPill")
        lay = QHBoxLayout(self)
        lay.setContentsMargins(12, 8, 14, 8)
        lay.setSpacing(10)
        bg, fg = T.KINDS[kind]
        dot = QLabel()
        dot.setFixedSize(10, 10)
        dot.setStyleSheet(f"background:{fg}; border-radius:5px;")
        lay.addWidget(dot)
        self.value = label("-", "statPillValue")
        lay.addWidget(self.value)
        lay.addWidget(label(title, "statPillLabel"))

    def set(self, v):
        self.value.setText(str(v))


def hline():
    f = QFrame()
    f.setFixedHeight(1)
    f.setStyleSheet(f"background:{T.BORDER};")
    return f


def spacer_h():
    w = QWidget()
    w.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Preferred)
    return w
