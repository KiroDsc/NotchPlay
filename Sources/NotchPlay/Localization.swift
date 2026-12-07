import Foundation

/// Mini i18n sans fichiers .strings — un dictionnaire key → (lang → texte).
/// Lit `Locale.current.language.languageCode`, fallback EN si langue absente.
/// Usage: `Loc.t("section.home")` ou `Loc.t("btn.save")`.
enum Loc {

    static var langCode: String {
        if #available(macOS 13.0, *) {
            return Locale.current.language.languageCode?.identifier ?? "en"
        }
        return Locale.current.languageCode ?? "en"
    }

    static func t(_ key: String) -> String {
        let lang = langCode
        if let translations = strings[key] {
            return translations[lang] ?? translations["en"] ?? key
        }
        return key
    }

    /// Variante interpolée : `Loc.t("task.count", 5)` → "5 tâches"
    static func t(_ key: String, _ args: CVarArg...) -> String {
        let format = t(key)
        return String(format: format, arguments: args)
    }

    private static let strings: [String: [String: String]] = [
        // Sections
        "section.home":      ["fr": "Accueil",         "en": "Home",         "es": "Inicio",       "de": "Start"],
        "section.music":     ["fr": "Musique",         "en": "Music",        "es": "Música",       "de": "Musik"],
        "section.clock":     ["fr": "Horloge",         "en": "Clock",        "es": "Reloj",        "de": "Uhr"],
        "section.processes": ["fr": "Tâches",          "en": "Tasks",        "es": "Tareas",       "de": "Prozesse"],
        "section.notes":     ["fr": "Notes",           "en": "Notes",        "es": "Notas",        "de": "Notizen"],
        "section.clipboard": ["fr": "Presse-papiers",  "en": "Clipboard",    "es": "Portapapeles", "de": "Zwischenablage"],
        "section.system":    ["fr": "Système",         "en": "System",       "es": "Sistema",      "de": "System"],
        "section.devtools":  ["fr": "Devtools",        "en": "Devtools",     "es": "Devtools",     "de": "Devtools"],
        "section.settings":  ["fr": "Réglages",        "en": "Settings",     "es": "Ajustes",      "de": "Einstellungen"],
        "section.launcher":  ["fr": "Apps",            "en": "Apps",         "es": "Apps",         "de": "Apps"],

        // Communs
        "btn.close":         ["fr": "Fermer",          "en": "Close",        "es": "Cerrar",       "de": "Schließen"],
        "btn.save":          ["fr": "Enregistrer",     "en": "Save",         "es": "Guardar",      "de": "Speichern"],
        "btn.delete":        ["fr": "Supprimer",       "en": "Delete",       "es": "Eliminar",     "de": "Löschen"],
        "btn.add":           ["fr": "Ajouter",         "en": "Add",          "es": "Añadir",       "de": "Hinzufügen"],
        "btn.open":          ["fr": "Ouvrir",          "en": "Open",         "es": "Abrir",        "de": "Öffnen"],
        "btn.edit":          ["fr": "Modifier",        "en": "Edit",         "es": "Editar",       "de": "Bearbeiten"],
        "btn.start":         ["fr": "Démarrer",        "en": "Start",        "es": "Iniciar",      "de": "Starten"],
        "btn.stop":          ["fr": "Arrêter",         "en": "Stop",         "es": "Detener",      "de": "Stoppen"],
        "btn.ok":            ["fr": "OK",              "en": "OK",           "es": "OK",           "de": "OK"],

        // Musique
        "music.none":        ["fr": "Aucune lecture en cours", "en": "Nothing playing", "es": "Nada reproduciéndose", "de": "Nichts läuft"],
        "music.lyrics":      ["fr": "Paroles",         "en": "Lyrics",       "es": "Letra",        "de": "Liedtext"],
        "music.player":      ["fr": "Lecteur",         "en": "Player",       "es": "Reproductor",  "de": "Player"],
        "music.lyrics.none": ["fr": "Pas de paroles trouvées", "en": "No lyrics found", "es": "No se encontraron letras", "de": "Keine Texte gefunden"],
        "music.share":       ["fr": "Copier le lien Spotify", "en": "Copy Spotify link", "es": "Copiar enlace", "de": "Spotify-Link kopieren"],

        // Horloge / Minuteur
        "clock.timer":       ["fr": "Minuteur",        "en": "Timer",        "es": "Temporizador", "de": "Timer"],
        "clock.pomodoro":    ["fr": "Pomodoro",        "en": "Pomodoro",     "es": "Pomodoro",     "de": "Pomodoro"],
        "clock.focus":       ["fr": "Focus",           "en": "Focus",        "es": "Enfoque",      "de": "Fokus"],
        "clock.break":       ["fr": "Pause",           "en": "Break",        "es": "Descanso",     "de": "Pause"],
        "clock.quick":       ["fr": "Minuteur rapide", "en": "Quick timer",  "es": "Rápido",       "de": "Schnell"],
        "clock.duration":    ["fr": "Durée en minutes","en": "Minutes",      "es": "Minutos",      "de": "Minuten"],
        "clock.running":     ["fr": "En cours",        "en": "Running",      "es": "Activo",       "de": "Läuft"],
        "clock.paused":      ["fr": "En pause",        "en": "Paused",       "es": "Pausado",      "de": "Pausiert"],
        "clock.done":        ["fr": "Terminé",         "en": "Done",         "es": "Terminado",    "de": "Fertig"],

        // Tâches (process manager)
        "proc.title":        ["fr": "Processus",       "en": "Processes",    "es": "Procesos",     "de": "Prozesse"],
        "proc.filter":       ["fr": "Filtrer par nom ou PID…", "en": "Filter by name or PID…", "es": "Filtrar por nombre o PID…", "de": "Nach Name oder PID filtern…"],
        "proc.name":         ["fr": "Process",         "en": "Process",      "es": "Proceso",      "de": "Prozess"],
        "proc.kill":         ["fr": "Terminer",        "en": "Terminate",    "es": "Terminar",     "de": "Beenden"],
        "proc.force":        ["fr": "Force",           "en": "Force",        "es": "Forzar",       "de": "Erzwingen"],

        // Notes
        "notes.todo":        ["fr": "À faire",         "en": "Pending",      "es": "Pendientes",   "de": "Offen"],
        "notes.done":        ["fr": "Terminées",       "en": "Done",         "es": "Hechas",       "de": "Erledigt"],
        "notes.all":         ["fr": "Toutes",          "en": "All",          "es": "Todas",        "de": "Alle"],
        "notes.empty":       ["fr": "Rien à faire. 🎉","en": "Nothing to do. 🎉", "es": "Nada que hacer. 🎉", "de": "Nichts zu tun. 🎉"],
        "notes.new":         ["fr": "Nouvelle tâche…", "en": "New task…",    "es": "Nueva tarea…", "de": "Neue Aufgabe…"],
        "notes.clear.done":  ["fr": "Supprimer les terminées", "en": "Clear completed", "es": "Borrar completadas", "de": "Erledigte löschen"],

        // Clipboard
        "clip.title":        ["fr": "Dernières copies","en": "Recent copies","es": "Copias recientes", "de": "Letzte Kopien"],
        "clip.empty":        ["fr": "Copie quelque chose — ça apparaîtra ici.",
                              "en": "Copy something — it will appear here.",
                              "es": "Copia algo — aparecerá aquí.",
                              "de": "Kopiere etwas — es erscheint hier."],

        // Home shortcuts
        "home.shortcuts":    ["fr": "Raccourcis",      "en": "Shortcuts",    "es": "Accesos",      "de": "Verknüpfungen"],
        "home.add_app":      ["fr": "Ajouter une app", "en": "Add an app",   "es": "Añadir app",   "de": "App hinzufügen"],
        "home.favorites":    ["fr": "Ajoute tes apps favorites", "en": "Add your favorite apps", "es": "Añade tus apps favoritas", "de": "Lieblings-Apps hinzufügen"],

        // Système
        "sys.title":         ["fr": "Système",         "en": "System",       "es": "Sistema",      "de": "System"],
        "sys.bluetooth":     ["fr": "Bluetooth",       "en": "Bluetooth",    "es": "Bluetooth",    "de": "Bluetooth"],

        // Devtools
        "dev.title":         ["fr": "Devtools",        "en": "Devtools",     "es": "Devtools",     "de": "Devtools"],
        "dev.killport":      ["fr": "Kill port TCP",   "en": "Kill TCP port","es": "Matar puerto TCP", "de": "TCP-Port killen"],
        "dev.flushdns":      ["fr": "Vider le cache DNS","en": "Flush DNS cache","es": "Vaciar DNS","de": "DNS-Cache leeren"],
        "dev.hidden":        ["fr": "Fichiers cachés (Finder)","en": "Hidden files (Finder)","es": "Archivos ocultos (Finder)","de": "Versteckte Dateien (Finder)"],
        "dev.hidden.on":     ["fr": "Affichés",        "en": "Shown",        "es": "Mostrados",    "de": "Sichtbar"],
        "dev.hidden.off":    ["fr": "Masqués",         "en": "Hidden",       "es": "Ocultos",      "de": "Versteckt"],

        // Apps
        "apps.open":         ["fr": "Apps ouvertes",   "en": "Running apps", "es": "Apps abiertas","de": "Offene Apps"],

        // Réglages
        "set.caffeine":      ["fr": "Garder l'écran éveillé (caffeine)",
                              "en": "Keep display awake (caffeine)",
                              "es": "Mantener pantalla despierta",
                              "de": "Bildschirm wachhalten"],
        "set.version":       ["fr": "Version",         "en": "Version",      "es": "Versión",      "de": "Version"],
        "set.source":        ["fr": "Source now playing", "en": "Now playing source", "es": "Fuente", "de": "Quelle"],
        "set.lyrics":        ["fr": "Paroles",         "en": "Lyrics",       "es": "Letra",        "de": "Liedtext"],
    ]
}
