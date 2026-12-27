from PySide6.QtCore import QByteArray, QRectF, Qt
from PySide6.QtGui import QIcon, QPainter, QPixmap
from PySide6.QtSvg import QSvgRenderer

# Renkler
BG = "#f5f6f8"
SURFACE = "#ffffff"
BORDER = "#e6e8ec"
TEXT = "#101828"
MUTED = "#667085"
SUBTLE = "#98a2b3"
PRIMARY = "#3b5bdb"
PRIMARY_HOVER = "#2f4bc0"
PRIMARY_SOFT = "#eef2ff"

KINDS = {  # rozet / ikon çipi renkleri: (zemin, yazı)
    "success": ("#ecfdf3", "#027a48"),
    "warning": ("#fffaeb", "#b54708"),
    "danger": ("#fef3f2", "#b42318"),
    "info": ("#eff4ff", "#3b5bdb"),
    "gray": ("#f2f4f7", "#475467"),
    "violet": ("#f4f3ff", "#5925dc"),
}

# Durum değeri -> rozet türü
STATUS_KIND = {
    "Ödendi": "success", "Aktif": "success", "Onaylandı": "success", "Tamamlandı": "success", "Boş": "success",
    "Giriş": "success", "İçeride": "success", "İzinli": "success", "INSERT": "success",
    "Kısmi Ödendi": "warning", "Beklemede": "warning", "Devam Ediyor": "warning", "Bakımda": "warning",
    "UPDATE": "warning", "Yüksek": "warning", "Atandı": "info", "Dolu": "info",
    "Ödenmedi": "danger", "Reddedildi": "danger", "Arızalı": "danger", "İptal": "danger", "Çıkış": "danger",
    "Dışarıda": "danger", "İzinsiz": "danger", "DELETE": "danger", "Acil": "danger",
    "Ayrıldı": "gray", "Pasif": "gray", "Normal": "gray", "Düşük": "gray",
}
BADGE_COLUMNS = {"Durum", "Yatak Durumu", "Oda Durumu", "Hareket", "İzin", "İşlem", "Öncelik", "Konum Durumu"}

# Ikonlar
# 24x24, çizgi tarzı basit SVG yolları
_ICONS = {
    "grid": '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/>'
            '<rect x="14" y="14" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/>',
    "users": '<circle cx="9" cy="7" r="4"/><path d="M3 21v-2a4 4 0 0 1 4-4h4a4 4 0 0 1 4 4v2"/>'
             '<path d="M16 3.13a4 4 0 0 1 0 7.75"/><path d="M21 21v-2a4 4 0 0 0-3-3.85"/>',
    "bed": '<path d="M2 4v16"/><path d="M2 8h18a2 2 0 0 1 2 2v10"/><path d="M2 17h20"/><path d="M6 8v9"/>',
    "swap": '<path d="M16 3l4 4-4 4"/><path d="M20 7H4"/><path d="M8 21l-4-4 4-4"/><path d="M4 17h16"/>',
    "wallet": '<rect x="2" y="5" width="20" height="15" rx="2"/><path d="M2 10h20"/><path d="M16 15h2"/>',
    "calendar": '<rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4"/><path d="M8 2v4"/><path d="M3 10h18"/>',
    "door": '<path d="M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4"/><path d="M10 17l5-5-5-5"/><path d="M15 12H3"/>',
    "briefcase": '<rect x="2" y="7" width="20" height="14" rx="2"/><path d="M16 21V5a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16"/>',
    "logout": '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5"/><path d="M21 12H9"/>',
    "chart": '<path d="M3 3v18h18"/><path d="M18 17V9"/><path d="M13 17V5"/><path d="M8 17v-3"/>',
    "history": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 3"/>',
    "search": '<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.35-4.35"/>',
    "plus": '<path d="M12 5v14"/><path d="M5 12h14"/>',
    "edit": '<path d="M12 20h9"/><path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"/>',
    "trash": '<path d="M3 6h18"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6"/>'
             '<path d="M14 11v6"/><path d="M9 6V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2"/>',
    "check": '<path d="M20 6L9 17l-5-5"/>',
    "x": '<path d="M18 6L6 18"/><path d="M6 6l12 12"/>',
    "refresh": '<path d="M21 12a9 9 0 1 1-3-6.7L21 8"/><path d="M21 3v5h-5"/>',
    "building": '<rect x="4" y="2" width="16" height="20" rx="2"/><path d="M9 22v-4h6v4"/><path d="M8 6h.01"/>'
                '<path d="M12 6h.01"/><path d="M16 6h.01"/><path d="M8 10h.01"/><path d="M12 10h.01"/>'
                '<path d="M16 10h.01"/><path d="M8 14h.01"/><path d="M12 14h.01"/><path d="M16 14h.01"/>',
    "alert": '<circle cx="12" cy="12" r="9"/><path d="M12 8v4"/><path d="M12 16h.01"/>',
    "info": '<circle cx="12" cy="12" r="9"/><path d="M12 16v-4"/><path d="M12 8h.01"/>',
    "user-plus": '<circle cx="9" cy="7" r="4"/><path d="M2 21v-2a4 4 0 0 1 4-4h6a4 4 0 0 1 4 4v2"/>'
                 '<path d="M19 8v6"/><path d="M22 11h-6"/>',
    "file": '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6"/>'
            '<path d="M16 13H8"/><path d="M16 17H8"/>',
    "tool": '<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 '
            '6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94z"/>',
    "play": '<path d="M7 4l13 8-13 8z"/>',
    "money": '<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="12" cy="12" r="2.5"/>'
             '<path d="M6 12h.01"/><path d="M18 12h.01"/>',
    "clock": '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    "list": '<path d="M8 6h13"/><path d="M8 12h13"/><path d="M8 18h13"/><path d="M3 6h.01"/>'
            '<path d="M3 12h.01"/><path d="M3 18h.01"/>',
    "power": '<path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.8 0"/>',
    "inbox": '<path d="M22 12h-6l-2 3h-4l-2-3H2"/><path d="M5.45 5.11L2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6'
             'l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z"/>',
}

_cache = {}


def pixmap(name, color=MUTED, size=18, stroke=2.0):
    key = (name, color, size, stroke)
    if key not in _cache:
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="{color}" '
               f'stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round">{_ICONS[name]}</svg>')
        renderer = QSvgRenderer(QByteArray(svg.encode()))
        pm = QPixmap(size * 2, size * 2)
        pm.fill(Qt.transparent)
        p = QPainter(pm)
        p.setRenderHint(QPainter.Antialiasing)
        renderer.render(p, QRectF(0, 0, size * 2, size * 2))
        p.end()
        pm.setDevicePixelRatio(2)
        _cache[key] = pm
    return _cache[key]


def icon(name, color=MUTED, active=None, size=18):
    ic = QIcon(pixmap(name, color, size))
    if active:
        ic.addPixmap(pixmap(name, active, size), QIcon.Normal, QIcon.On)
        ic.addPixmap(pixmap(name, active, size), QIcon.Active, QIcon.On)
    return ic


# Stil sayfası
QSS = f"""
* {{ font-family: "Segoe UI"; font-size: 10pt; color: {TEXT}; }}
QMainWindow, #content {{ background: {BG}; }}
QToolTip {{ background: {TEXT}; color: white; border: none; padding: 6px 8px; border-radius: 6px; }}

/* ---- kenar menü ---- */
#sidebar {{ background: {SURFACE}; border-right: 1px solid {BORDER}; }}
#brandTitle {{ font-size: 13pt; font-weight: 700; }}
#brandSub {{ color: {MUTED}; font-size: 9pt; }}
#navGroup {{ color: {SUBTLE}; font-size: 8pt; font-weight: 700; letter-spacing: 1px; padding: 14px 0 4px 14px; }}
QPushButton#nav {{ text-align: left; padding: 8px 12px; border: none; border-radius: 8px;
                   background: transparent; color: #344054; font-weight: 500; }}
QPushButton#nav:hover {{ background: #f2f4f7; }}
QPushButton#nav:checked {{ background: {PRIMARY_SOFT}; color: {PRIMARY}; font-weight: 600; }}
#dbStatus {{ background: #f9fafb; border: 1px solid {BORDER}; border-radius: 10px; }}
#dbStatusText {{ color: {MUTED}; font-size: 9pt; }}

/* ---- sayfa başlığı ---- */
#pageTitle {{ font-size: 17pt; font-weight: 700; }}
#pageSub {{ color: {MUTED}; }}
#sectionTitle {{ font-size: 11pt; font-weight: 600; }}
#sectionSub {{ color: {MUTED}; font-size: 9pt; }}
#muted {{ color: {MUTED}; }}
#fieldLabel {{ color: #344054; font-weight: 600; font-size: 9pt; }}

/* ---- kartlar ---- */
#card {{ background: {SURFACE}; border: 1px solid {BORDER}; border-radius: 12px; }}
#kpiLabel {{ color: {MUTED}; font-size: 9pt; }}
#kpiValue {{ font-size: 16pt; font-weight: 700; }}
#kpiHint {{ color: {SUBTLE}; font-size: 8pt; }}
#infoBox {{ background: #f9fafb; border: 1px solid {BORDER}; border-radius: 10px; }}
#detailName {{ font-size: 13pt; font-weight: 700; }}
#detailKey {{ color: {MUTED}; font-size: 9pt; }}
#detailVal {{ font-weight: 600; }}
#statPill {{ background: {SURFACE}; border: 1px solid {BORDER}; border-radius: 10px; }}
#statPillValue {{ font-size: 13pt; font-weight: 700; }}
#statPillLabel {{ color: {MUTED}; font-size: 9pt; }}

/* ---- düğmeler ---- */
QPushButton {{ border-radius: 8px; padding: 7px 14px; font-weight: 600; }}
QPushButton[kind="primary"] {{ background: {PRIMARY}; color: white; border: 1px solid {PRIMARY}; }}
QPushButton[kind="primary"]:hover {{ background: {PRIMARY_HOVER}; }}
QPushButton[kind="primary"]:disabled {{ background: #a5b4fc; border-color: #a5b4fc; }}
QPushButton[kind="secondary"] {{ background: {SURFACE}; color: #344054; border: 1px solid #d0d5dd; }}
QPushButton[kind="secondary"]:hover {{ background: #f9fafb; }}
QPushButton[kind="danger"] {{ background: {SURFACE}; color: #b42318; border: 1px solid #fda29b; }}
QPushButton[kind="danger"]:hover {{ background: #fef3f2; }}
QPushButton[kind="dangerSolid"] {{ background: #d92d20; color: white; border: 1px solid #d92d20; }}
QPushButton[kind="dangerSolid"]:hover {{ background: #b42318; }}
QPushButton[kind="success"] {{ background: #079455; color: white; border: 1px solid #079455; }}
QPushButton[kind="success"]:hover {{ background: #067647; }}

/* ---- giriş alanları ---- */
QLineEdit, QComboBox, QDateEdit, QSpinBox {{
    background: {SURFACE}; border: 1px solid #d0d5dd; border-radius: 8px; padding: 6px 10px; min-height: 20px;
    selection-background-color: {PRIMARY}; selection-color: white; }}
QLineEdit:focus, QComboBox:focus, QDateEdit:focus {{ border: 1px solid {PRIMARY}; }}
QLineEdit[search="true"] {{ padding-left: 32px; }}
QComboBox::drop-down, QDateEdit::drop-down {{ border: none; width: 26px; }}
QComboBox::down-arrow, QDateEdit::down-arrow {{ image: url(__ARROW__); width: 12px; height: 12px; }}
QComboBox QAbstractItemView {{ background: white; border: 1px solid {BORDER}; border-radius: 8px; padding: 4px;
    outline: none; selection-background-color: {PRIMARY_SOFT}; selection-color: {TEXT}; }}
QComboBox QAbstractItemView::item {{ min-height: 28px; padding: 0 8px; }}
QCalendarWidget QWidget {{ alternate-background-color: #f9fafb; }}
QCalendarWidget QToolButton {{ color: {TEXT}; font-weight: 600; background: transparent; padding: 4px; }}
QCalendarWidget #qt_calendar_navigationbar {{ background: white; }}

/* ---- tablolar ---- */
QTableView {{ background: {SURFACE}; border: none; gridline-color: transparent; outline: none;
              selection-background-color: {PRIMARY_SOFT}; selection-color: {TEXT}; alternate-background-color: #fafbfc; }}
QTableView::item {{ padding: 0 10px; border-bottom: 1px solid #f0f1f4; }}
QTableView::item:selected {{ background: {PRIMARY_SOFT}; color: {TEXT}; }}
QHeaderView {{ background: transparent; }}
QHeaderView::section {{ background: #f9fafb; color: {MUTED}; font-size: 9pt; font-weight: 600; border: none;
                        border-bottom: 1px solid {BORDER}; padding: 9px 10px; }}
QHeaderView::section:hover {{ color: {TEXT}; }}
QTableCornerButton::section {{ background: #f9fafb; border: none; }}

/* ---- kaydırma çubukları ---- */
QScrollBar:vertical {{ background: transparent; width: 10px; margin: 2px; }}
QScrollBar::handle:vertical {{ background: #d0d5dd; border-radius: 3px; min-height: 30px; }}
QScrollBar::handle:vertical:hover {{ background: #98a2b3; }}
QScrollBar:horizontal {{ background: transparent; height: 10px; margin: 2px; }}
QScrollBar::handle:horizontal {{ background: #d0d5dd; border-radius: 3px; min-width: 30px; }}
QScrollBar::add-line, QScrollBar::sub-line {{ width: 0; height: 0; }}
QScrollBar::add-page, QScrollBar::sub-page {{ background: transparent; }}
QScrollArea {{ background: transparent; border: none; }}
QScrollArea > QWidget > QWidget {{ background: transparent; }}

/* ---- sekmeler ---- */
QTabWidget::pane {{ border: none; }}
QTabBar::tab {{ background: transparent; color: {MUTED}; padding: 8px 4px; margin-right: 22px; font-weight: 600;
                border-bottom: 2px solid transparent; }}
QTabBar::tab:selected {{ color: {PRIMARY}; border-bottom: 2px solid {PRIMARY}; }}
QTabBar::tab:hover {{ color: {TEXT}; }}

/* ---- rapor listesi ---- */
QListWidget#reportList {{ background: transparent; border: none; outline: none; }}
QListWidget#reportList::item {{ padding: 9px 10px; border-radius: 8px; margin: 1px 0; color: #344054; }}
QListWidget#reportList::item:hover {{ background: #f2f4f7; }}
QListWidget#reportList::item:selected {{ background: {PRIMARY_SOFT}; color: {PRIMARY}; }}

/* ---- diyaloglar ---- */
QDialog {{ background: {SURFACE}; }}
#dialogTitle {{ font-size: 13pt; font-weight: 700; }}
#formError {{ background: #fef3f2; color: #b42318; border: 1px solid #fecdca; border-radius: 8px; padding: 8px 10px; }}
#toast {{ border-radius: 10px; }}
"""
