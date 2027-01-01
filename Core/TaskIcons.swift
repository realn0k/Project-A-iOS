import Foundation

/// Picks an icon for a task by the words of its title, before the whole catalog is searched.
enum TaskIcons {
    /// Beginnings of words, Russian and English, and the symbol for them.
    private static let table: [(symbol: String, stems: String)] = [
        ("figure.arms.open", "зарядк размин exercis"), ("figure.flexibility", "растяж стретч stretch"), ("figure.yoga", "йог yoga"), ("figure.run", "бег пробеж побег jog run"),
        ("figure.walk", "прогул погуля пройтись шагов ходьб walk steps"), ("dumbbell.fill", "трениров качал спортзал штанг gym workout training"),
        ("figure.pool.swim", "плава бассейн swim pool"), ("figure.outdoor.cycle", "велосип велик bike cycling"), ("soccerball", "футбол football soccer"), ("basketball.fill", "баскетбол basketball"),
        ("cart.fill", "купи закуп магаз продукт молок buy shop groceries"), ("bag.fill", "пакет покупк"), ("shippingbox.fill", "посылк доставк заказ parcel delivery order"),
        ("phone.fill", "позвон звонок звони перезвон call phone"), ("envelope.fill", "письм почт mail email"), ("message.fill", "сообщен ответи написать reply message"),
        ("video.fill", "созвон видеозвон zoom"), ("person.2.fill", "встреч встрет свидан друзья друз гост meet friends"), ("person.3.fill", "собран совещан команд team"),
        ("pills.fill", "таблет лекарств витамин добавк креатин омег pill vitamin medicine"), ("cross.case.fill", "аптек аптечк pharmacy"), ("stethoscope", "врач доктор поликлин анализ осмотр терапевт doctor checkup"),
        ("mouth.fill", "зуб стоматолог дантист dentist teeth"), ("eye.fill", "окулист очки линз"), ("drop.fill", "вода воды водичк выпить попить water drink"),
        ("book.fill", "книг почита прочита чтен читат read book"), ("graduationcap.fill", "урок уроки учеб учит выучит экзамен лекц курсов курсы зачет семинар study exam lesson course"),
        ("pencil.and.ruler.fill", "домашн дз homework"), ("character.book.closed.fill", "английск немецк испанск язык слова language words"), ("book.closed.fill", "дневник журнал journal diary"),
        ("sparkles", "убор убра убир прибра порядок clean tidy"), ("washer.fill", "стирк постира бель laundry"), ("bubbles.and.sparkles.fill", "помы мыть посуд wash dishes"),
        ("trash.fill", "мусор вынес trash garbage"), ("tshirt.fill", "погладить гладить одежд футболк ironing clothes"), ("fan.floor.fill", "пылесос проветр vacuum"),
        ("frying.pan.fill", "приготов сготов пригото жарить варить cook"), ("fork.knife", "завтрак обед ужин поесть перекус еда рецепт ресторан кафе breakfast lunch dinner meal"),
        ("cup.and.saucer.fill", "кофе чай coffee tea"), ("creditcard.fill", "оплат заплат платеж карт подписк квартплат коммунал pay bill subscription"), ("banknote.fill", "деньг зарплат долг налог отложить накоп money salary tax"),
        ("building.columns.fill", "банк госуслуг мфц паспорт bank passport"), ("briefcase.fill", "работ офис начальн work office"), ("doc.text.fill", "отчет документ справк договор заявлен report document"),
        ("folder.fill", "проект project"), ("chart.bar.fill", "презентац статист график presentation"), ("desktopcomputer", "компьют ноутбук сайт программ computer laptop"), ("iphone", "телефон айфон"),
        ("battery.100.bolt", "заряди подзаряд charge"), ("bed.double.fill", "сон спать лечь поспать выспа кровать постель sleep bed"), ("alarm.fill", "проснут подъем встать будильник wake alarm"),
        ("moon.stars.fill", "вечер ночь evening night"), ("sunrise.fill", "утро утренн morning"), ("pawprint.fill", "собак кошк коту кота корм ветеринар щен котен dog cat pet vet"),
        ("leaf.fill", "полить полей цвет растен огород дача plant garden"), ("car.fill", "машин авто шиномонт техосмотр car"), ("fuelpump.fill", "заправ бензин fuel"),
        ("bus.fill", "автобус трамва маршрут bus"), ("tram.fill", "поезд электричк метро train"), ("airplane", "самолет поездк путешеств рейс flight trip travel"), ("suitcase.fill", "чемодан вещи багаж собраться pack luggage"),
        ("beach.umbrella.fill", "отпуск море пляж каникул vacation beach"), ("ticket.fill", "билет концерт театр выставк ticket concert"), ("film.fill", "фильм кино movie film"), ("tv.fill", "сериал телевиз series"),
        ("music.note", "музык песн music"), ("guitars.fill", "гитар guitar"), ("gamecontroller.fill", "игра играть поигра приставк game"), ("camera.fill", "фото сфотограф photo"),
        ("gift.fill", "подар gift present"), ("birthday.cake.fill", "рожден юбилей birthday"), ("scissors", "стриж постри парикмах барбер haircut barber"), ("shower.fill", "душ shower"), ("bathtub.fill", "ванн bath"),
        ("comb.fill", "причес уклад hair"), ("wrench.and.screwdriver.fill", "ремонт почин собрать мебел прикрут fix repair"), ("hammer.fill", "построи прибит build"), ("lightbulb.fill", "лампоч идея придума idea"),
        ("figure.and.child.holdinghands", "ребен ребят детск сын дочк садик kids child"), ("house.fill", "дом квартир дома home"), ("heart.fill", "мама маме папе папа бабушк родител любим mom dad parents love"),
        ("brain.head.profile", "медитац подума психолог meditat therapy"), ("wind", "дыхан дышать breath"), ("nosign", "не курить бросить сигарет алкогол smoking"), ("scalemass.fill", "взвес вес weigh"),
        ("target", "цель план goal plan"), ("list.bullet", "список list"),
    ]

    private static let stems: [(stem: String, symbol: String)] = table.flatMap { row in row.stems.split(separator: " ").map { (String($0), row.symbol) } }

    /// Symbols in the order of the words of the title. Short stems have to match the whole word.
    static func guess(_ title: String) -> [String] {
        let words = title.lowercased().replacingOccurrences(of: "ё", with: "е").components(separatedBy: CharacterSet.letters.inverted).filter { $0.count > 1 }
        var out: [String] = []
        for word in words {
            let found = stems.filter { $0.stem.count < 4 ? word == $0.stem : word.hasPrefix($0.stem) }.max { $0.stem.count < $1.stem.count }
            if let found, !out.contains(found.symbol) { out.append(found.symbol) }
        }
        return out
    }
}
