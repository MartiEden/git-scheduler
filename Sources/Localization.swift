import Foundation

enum Language: String, CaseIterable, Identifiable {
    case system, en, es, it, ru
    var id: String { rawValue }

    static let storageKey = "language"

    static var selected: Language {
        Language(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system
    }

    static var current: Language {
        let choice = selected
        guard choice == .system else { return choice }
        let supported: [Language] = [.en, .es, .it, .ru]
        for identifier in Locale.preferredLanguages {
            let code = String(identifier.prefix(2))
            if let match = supported.first(where: { $0.rawValue == code }) { return match }
        }
        return .en
    }

    var title: String {
        switch self {
        case .system: return tr("language.system")
        case .en: return "English"
        case .es: return "Español"
        case .it: return "Italiano"
        case .ru: return "Русский"
        }
    }

    var locale: Locale { Locale(identifier: (self == .system ? Language.current : self).rawValue) }
}

func tr(_ key: String, _ args: CVarArg...) -> String {
    guard let row = Strings.table[key] else { return key }
    let template: String
    switch Language.current {
    case .es: template = row.es
    case .it: template = row.it
    case .ru: template = row.ru
    default: template = row.en
    }
    return args.isEmpty ? template : String(format: template, locale: Language.current.locale, arguments: args)
}

private enum Strings {
    typealias Row = (en: String, es: String, it: String, ru: String)

    static let table: [String: Row] = [
        "language.system": ("System", "Sistema", "Sistema", "Системный"),

        "app.running.title": ("Git Scheduler is already running", "Git Scheduler ya está en ejecución", "Git Scheduler è già in esecuzione", "Git Scheduler уже запущен"),
        "app.running.text": ("The app is already running — it is in the Dock and in the menu bar (clock icon).", "La app ya está en ejecución: está en el Dock y en la barra de menús (icono de reloj).", "L'app è già in esecuzione: si trova nel Dock e nella barra dei menu (icona dell'orologio).", "Приложение уже работает — оно в Dock и в строке меню (иконка с часами)."),
        "log.empty": ("Log is empty", "El registro está vacío", "Il log è vuoto", "Лог пуст"),

        "status.scheduled": ("Scheduled", "Programado", "Pianificato", "Запланировано"),
        "status.running": ("Running", "En ejecución", "In esecuzione", "Выполняется"),
        "status.done": ("Done", "Hecho", "Completato", "Готово"),
        "status.failed": ("Failed", "Error", "Errore", "Ошибка"),
        "status.cancelled": ("Cancelled", "Cancelado", "Annullato", "Отменено"),
        "status.overdue": ("Overdue", "Vencido", "Scaduto", "Просрочено"),

        "error.noExecutable": ("App executable not found", "No se encontró el ejecutable de la app", "Eseguibile dell'app non trovato", "Не найден исполняемый файл приложения"),
        "run.skipStatus": ("Skipped: status %@", "Omitido: estado %@", "Saltato: stato %@", "Пропуск: статус %@"),
        "run.start": ("Start: %@ [%@]", "Inicio: %@ [%@]", "Avvio: %@ [%@]", "Старт: %@ [%@]"),
        "run.skipBranch": ("Skipped: branch '%@' is checked out, expected '%@'", "Omitido: la rama activa es '%@', se esperaba '%@'", "Saltato: il branch attivo è '%@', atteso '%@'", "Пропуск: открыта ветка '%@', ожидалась '%@'"),
        "run.addFailed": ("git add failed", "Error en git add", "Errore in git add", "Ошибка git add"),
        "run.commitFailed": ("git commit failed", "Error en git commit", "Errore in git commit", "Ошибка git commit"),
        "run.committed": ("Commit %@ created", "Commit %@ creado", "Commit %@ creato", "Коммит %@ создан"),
        "run.pushFailed": ("Commit %@ created, but push failed", "Commit %@ creado, pero el push falló", "Commit %@ creato, ma il push è fallito", "Коммит %@ создан, но push упал"),
        "run.pushed": ("Commit %@ created and pushed", "Commit %@ creado y enviado", "Commit %@ creato e inviato", "Коммит %@ создан и запушен"),

        "tab.branch": ("Branch", "Rama", "Branch", "Ветка"),
        "tab.commit": ("Commit", "Commit", "Commit", "Коммит"),
        "tab.jobs": ("Jobs", "Tareas", "Attività", "Задачи"),
        "tab.settings": ("Settings", "Ajustes", "Impostazioni", "Настройки"),
        "footer.scheduled": ("%ld scheduled", "%ld programados", "%ld pianificati", "%ld запланировано"),
        "footer.quit": ("Quit", "Salir", "Esci", "Выйти"),

        "repo.label": ("Repository", "Repositorio", "Repository", "Репозиторий"),
        "repo.reload": ("Reload repository list", "Recargar la lista de repositorios", "Ricarica l'elenco dei repository", "Перечитать список репозиториев"),
        "repo.select": ("Select a repository", "Selecciona un repositorio", "Seleziona un repository", "Выберите репозиторий"),

        "branch.type": ("Type", "Tipo", "Tipo", "Тип"),
        "branch.ticket": ("Ticket key", "Clave del ticket", "Chiave del ticket", "Ключ тикета"),
        "branch.description": ("Description", "Descripción", "Descrizione", "Описание"),
        "branch.from": ("From branch (%ld)", "Desde la rama (%ld)", "Dal branch (%ld)", "От ветки (%ld)"),
        "branch.filter": ("filter: release/44, prerelease, master…", "filtro: release/44, prerelease, master…", "filtro: release/44, prerelease, master…", "фильтр: release/44, prerelease, master…"),
        "branch.none": ("No branches found", "No se encontraron ramas", "Nessun branch trovato", "Ветки не найдены"),
        "branch.push": ("Push to origin right away (-u)", "Enviar a origin de inmediato (-u)", "Invia subito a origin (-u)", "Сразу запушить в origin (-u)"),
        "branch.result": ("Result", "Resultado", "Risultato", "Итог"),
        "branch.dirty": ("%ld changed files in the working copy — they will move to the new branch.", "%ld archivos modificados en la copia de trabajo: pasarán a la nueva rama.", "%ld file modificati nella copia di lavoro: passeranno al nuovo branch.", "В рабочей копии %ld изменённых файлов — они перейдут в новую ветку."),
        "branch.create": ("Create branch", "Crear rama", "Crea branch", "Создать ветку"),

        "commit.branch": ("Branch", "Rama", "Branch", "Ветка"),
        "commit.commits": ("Commits", "Commits", "Commit", "Коммиты"),
        "commit.add": ("Add another commit", "Añadir otro commit", "Aggiungi un altro commit", "Добавить ещё один коммит"),
        "commit.remove": ("Remove current commit", "Eliminar el commit actual", "Rimuovi il commit corrente", "Удалить текущий коммит"),
        "commit.files": ("Files #%ld (%ld/%ld)", "Archivos #%ld (%ld/%ld)", "File #%ld (%ld/%ld)", "Файлы #%ld (%ld/%ld)"),
        "commit.allFree": ("All free", "Todos libres", "Tutti liberi", "Все свободные"),
        "commit.none": ("None", "Ninguno", "Nessuno", "Ничего"),
        "commit.noChanges": ("No changed files", "No hay archivos modificados", "Nessun file modificato", "Нет изменённых файлов"),
        "commit.message": ("Message", "Mensaje", "Messaggio", "Сообщение"),
        "commit.when": ("When", "Cuándo", "Quando", "Когда"),
        "commit.push": ("Push after each commit", "Enviar después de cada commit", "Invia dopo ogni commit", "Запушить после каждого коммита"),
        "commit.issue.noFiles": ("no files", "sin archivos", "nessun file", "нет файлов"),
        "commit.issue.noMessage": ("no message", "sin mensaje", "nessun messaggio", "нет сообщения"),
        "commit.issue.past": ("time is in the past", "la hora ya pasó", "l'orario è nel passato", "время в прошлом"),
        "commit.schedule": ("Schedule", "Programar", "Pianifica", "Запланировать"),
        "commit.scheduleAll": ("Schedule all (%ld)", "Programar todos (%ld)", "Pianifica tutti (%ld)", "Запланировать все (%ld)"),
        "commit.inPlan": ("scheduled %@", "programado %@", "pianificato %@", "в плане %@"),
        "commit.inJob": ("Already in a job: %@", "Ya está en una tarea: %@", "Già in un'attività: %@", "Уже в задаче: %@"),
        "commit.scheduled": ("Scheduled for %@: %@ — %@", "Programado para %@: %@ — %@", "Pianificato per %@: %@ — %@", "Запланировано на %@: %@ — %@"),
        "commit.scheduleFailed": ("Failed to schedule for %@: %@", "No se pudo programar para %@: %@", "Impossibile pianificare per %@: %@", "Не удалось запланировать на %@: %@"),
        "files.count": ("%ld file(s)", "%ld archivo(s)", "%ld file", "%ld файл(ов)"),

        "jobs.empty": ("No jobs", "No hay tareas", "Nessuna attività", "Задач нет"),
        "jobs.refresh": ("Refresh", "Actualizar", "Aggiorna", "Обновить"),
        "jobs.clear": ("Clear finished", "Borrar finalizadas", "Rimuovi completate", "Очистить завершённые"),
        "jobs.runNow": ("Run now", "Ejecutar ahora", "Esegui ora", "Выполнить сейчас"),
        "jobs.cancel": ("Cancel", "Cancelar", "Annulla", "Отменить"),
        "jobs.log": ("Log", "Registro", "Log", "Лог"),
        "jobs.delete": ("Delete", "Eliminar", "Elimina", "Удалить"),

        "settings.language": ("Language", "Idioma", "Lingua", "Язык"),
        "settings.folder": ("Repositories folder", "Carpeta de repositorios", "Cartella dei repository", "Папка с репозиториями"),
        "settings.choose": ("Choose…", "Elegir…", "Scegli…", "Выбрать…"),
        "settings.found": ("Repositories found", "Repositorios encontrados", "Repository trovati", "Найдено репозиториев"),
        "settings.origin": ("Repository git path (origin)", "Ruta git del repositorio (origin)", "Percorso git del repository (origin)", "Git-путь репозитория (origin)"),
        "settings.reset": ("Reset", "Restablecer", "Ripristina", "Сбросить"),
        "settings.save": ("Save", "Guardar", "Salva", "Сохранить"),
        "settings.error": ("Error: %@", "Error: %@", "Errore: %@", "Ошибка: %@"),
        "settings.data": ("Job data", "Datos de tareas", "Dati delle attività", "Данные задач"),
        "settings.openFolder": ("Open folder", "Abrir carpeta", "Apri cartella", "Открыть папку"),
        "settings.note": ("Each job is a separate LaunchAgent in ~/Library/LaunchAgents. It runs even if the app is closed. If the Mac was off at the scheduled time, the job stays “overdue” — you can run it manually.", "Cada tarea es un LaunchAgent independiente en ~/Library/LaunchAgents. Se ejecuta aunque la app esté cerrada. Si el Mac estaba apagado a la hora prevista, la tarea queda «vencida» y puedes ejecutarla manualmente.", "Ogni attività è un LaunchAgent separato in ~/Library/LaunchAgents. Viene eseguita anche se l'app è chiusa. Se il Mac era spento all'orario previsto, l'attività resta «scaduta» e puoi eseguirla manualmente.", "Каждая задача — отдельный LaunchAgent в ~/Library/LaunchAgents. Она выполнится, даже если приложение закрыто. Если Mac был выключен в момент запуска, задача останется «просроченной» — её можно выполнить вручную.")
    ]
}
