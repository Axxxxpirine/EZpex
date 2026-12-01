"""Languages EZpex ships, with the localized addon-list titles of its packs."""

# English is Polestar's own language; the others have a Polestar_<locale> pack.
LOCALES = ("enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW")
TRANSLATED = tuple(code for code in LOCALES if code != "enUS")

LANGUAGE = {
    "enUS": "English", "deDE": "Deutsch", "esES": "Español (España)", "esMX": "Español (Latinoamérica)",
    "frFR": "Français", "koKR": "한국어", "ptBR": "Português", "ruRU": "Русский",
    "zhCN": "简体中文", "zhTW": "繁體中文",
}

NOTES = {
    "enUS": "Quest tracker, leveling guides and walking routes for WoW Forever.",
    "deDE": "Questtracker, Levelguides und Fußwege für WoW Forever.",
    "esES": "Seguimiento de misiones, guías de subida de nivel y rutas a pie para WoW Forever.",
    "esMX": "Rastreador de misiones, guías de subida de nivel y rutas a pie para WoW Forever.",
    "frFR": "Suivi de quêtes, guides de progression et trajets pour WoW Forever.",
    "koKR": "WoW Forever용 퀘스트 추적기, 레벨업 가이드와 도보 경로.",
    "ptBR": "Rastreador de missões, guias de evolução e rotas a pé para WoW Forever.",
    "ruRU": "Список заданий, гайды по прокачке и пешие маршруты для WoW Forever.",
    "zhCN": "适用于 WoW Forever 的任务追踪、升级指南与步行路线。",
    "zhTW": "適用於 WoW Forever 的任務追蹤、升級指南與步行路線。",
}


def localized_notes():
    """TOC lines describing the main addon in each client language."""
    lines = [f"## Notes: {NOTES['enUS']}"]
    lines += [f"## Notes-{code}: {NOTES[code]}" for code in TRANSLATED]
    return lines
