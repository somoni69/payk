/// Строки разделов «Чаты», «Мои подарки», «Проверка паспорта» и «Личный подарок»
/// (синхронизировано с `loyalty-app/src/shared/i18n/ru.ts` и `tj.ts`, 05–08.12.2026).
const chatsGiftsRu = <String, String>{
  'profile.chats': 'Чаты',
  'chats.title': 'Чаты',
  'chats.offTitle': 'Чаты пока недоступны',
  'chats.offText': 'Скоро здесь можно будет написать магазину.',
  'chats.writeUs': 'Напишите нам',
  'chats.jobs': 'Вакансии',
  'chats.auto': 'авто',
  'chats.edited': 'изменено',
  'chats.emptyTitle': 'Напишите магазину',
  'chats.emptyText':
      'Спросите о товарах, подарках или бонусах — ответим в рабочее время.',
  'chats.toList': 'Ко всем чатам',
  'chats.cardButtons': 'Варианты ответа',
  'chats.cardDone': 'Ваш ответ: {answer}',
  'store.write': 'Написать',

  // Подарок ко дню рождения и «Мои подарки»
  'gifts.title': 'Подарок ко дню рождения',
  'gifts.myTitle': 'Мои подарки',
  'gifts.hello': '{name}, с днём рождения!',
  'gifts.from': 'От {company}',
  'gifts.hidden': 'Для вас есть подарок — подтвердите дату рождения',
  'gifts.get': 'Получить подарок',
  'gifts.checking': 'Документ на проверке — ответ придёт в чат магазина',
  'gifts.toChat': 'Перейти в чат',
  'gifts.or': 'или',
  'gifts.until': 'До {date} включительно · осталось {left}',
  'gifts.leftDays': '{d} дн. {h} ч',
  'gifts.leftHours': '{h} ч {m} мин',
  'gifts.notStarted': 'Подарок заработает {date} в 00:00',
  'gifts.showCode': 'Покажите этот код кассиру',
  'gifts.codeRenew': 'Новый код через {s} с',
  'gifts.optAmount': '−{amount} при чеке от {min}',
  'gifts.optAmountAny': '−{amount} от суммы чека',
  'gifts.optItem': 'При заказе от {min}',
  'gifts.optItemFree': 'Бесплатно',
  'gifts.replace': 'Заменить на {bonus} бонусов',
  'gifts.replaceFrom': 'С {date} подарок можно заменить на {bonus} бонусов',
  'gifts.replace1Title': 'Заменить подарок на {bonus} бонусов?',
  'gifts.replace1Text': 'Подарок сгорит, бонусы придут на счёт сразу.',
  'gifts.replace1Yes': 'Да, заменить',
  'gifts.replace2Title': 'Точно заменить?',
  'gifts.replace2Text': 'Вернуть подарок после замены нельзя.',
  'gifts.replace2Yes': 'Заменить',
  'gifts.replacedToast': '+{bonus} бонусов на счёте',
  'gifts.used': 'Подарок получен',
  'gifts.usedAt': '{date}, {terminal}',
  'gifts.replaced': 'Подарок заменён на бонусы',
  'gifts.expired': 'Срок подарка истёк',
  'gifts.cancelled': 'Подарок отменён',
  'gifts.empty': 'Подарков пока нет',
  'gifts.emptyText': 'Ко дню рождения здесь появится подарок от магазина',
  'gifts.off': 'Подарки ко дню рождения пока недоступны',
  'gifts.past': 'Прошлые подарки',
  'gifts.codePaused':
      'Открыт код личного подарка — одновременно работает только один код',
  'gifts.certCode': 'Показать код сертификата',
  'home.giftOpen': 'Открыть подарок',

  // Личные подарки
  'pgift.title': 'Личные подарки',
  'pgift.sent': 'Ждёт вас в магазине',
  'pgift.picked': 'Получен {date}',
  'pgift.pickedShort': 'Получен',
  'pgift.expired': 'Срок получения прошёл',
  'pgift.cancelled': 'Отменён магазином',
  'pgift.until': 'Заберите до {date} включительно',
  'pgift.size': 'размер {size}',
  'pgift.show': 'Показать код кассиру',
  'pgift.hide': 'Скрыть код',

  // Код, оплата, настройки и история
  'code.gift': 'Применить подарок ко дню рождения',
  'code.giftHint': 'Касса применит подарок, если чек подходит: {opts}',
  'pay.gift': 'Подарок ко дню рождения −{amount}',
  'pay.giftMin': 'Подарок действует от {amount}',
  'pay.giftLocked': 'Подарок применён. Убрать его может кассир',
  'pay.giftRow': 'Подарок ко дню рождения',
  'settings.greetings': 'Поздравления',
  'settings.greetingsHint': 'Поздравления придут только в чат магазина',
  'history.type.bday_alt': 'Бонусы вместо подарка',
  'history.type.job_bonus': 'Бонус за работу',
  'history.type.job_ref_bonus': 'Бонус за приглашённого на работу',

  // Проверка паспорта
  'passport.title': 'Фото паспорта',
  'passport.consent': 'Согласен на обработку персональных данных.',
  'passport.more': 'Подробнее',
  'passport.camera': 'Сфотографировать',
  'passport.gallery': 'Из галереи',
  'passport.sent': 'Фото отправлено на проверку',
  'passport.nameRequired': 'Укажите фамилию в профиле.',
  'passport.toProfile': 'Открыть профиль',
  'passport.notImage': 'Нужна фотография паспорта',
  'passport.hint': 'Весь разворот, без бликов, при хорошем свете',
  'passport.shoot': 'Снять',
  'passport.send': 'Отправить',
  'passport.retake': 'Переснять',
  'passport.close': 'Закрыть камеру',
  'passport.noCamera':
      'Нет доступа к камере. Сфотографируйте паспорт камерой телефона.',
  'passport.openCamera': 'Открыть камеру телефона',

  // Исправить дату рождения
  'bdate.title': 'Исправить дату рождения',
  'bdate.text':
      'Укажите дату рождения точно как в паспорте: день, месяц и год.',
  'bdate.day': 'День',
  'bdate.month': 'Месяц',
  'bdate.year': 'Год',
  'bdate.save': 'Сохранить',
  'bdate.invalid': 'Такой даты нет — проверьте день, месяц и год',
  'bdate.issued': 'Подарок открыт!',
  'bdate.issuedText':
      'Дата подтверждена. Подарок ждёт вас в «Моих подарках».',
  'bdate.toGifts': 'Мои подарки',
  'bdate.fixed': 'Дата исправлена, ждём вас {date}!',
  'bdate.done': 'Хорошо',

  // Правовой экран обработки фото паспорта
  'legal.passportTitle': 'Обработка фото паспорта',
  'legal.passport1':
      'Фото паспорта нужно только для проверки даты рождения, когда вы получаете подарок ко дню рождения.',
  'legal.passport2':
      'Чтобы прочитать данные, фото передаётся Google (Gemini).',
  'legal.passport3':
      'Фото хранится в зашифрованном виде и удаляется через 30 дней.',
  'legal.passport4':
      'После проверки в ПАЙК остаются только дата рождения и итог проверки.',
  'legal.passport5':
      'Согласие можно отозвать одним сообщением в чате магазина.',
  'legal.passportDraft':
      'Предварительный текст — окончательную редакцию готовит юрист.',
};

const chatsGiftsTj = <String, String>{
  'profile.chats': 'Чатҳо',
  'chats.title': 'Чатҳо',
  'chats.offTitle': 'Чатҳо ҳоло дастрас нестанд',
  'chats.offText': 'Ба наздикӣ дар ин ҷо ба мағоза навиштан мумкин мешавад.',
  'chats.writeUs': 'Ба мо нависед',
  'chats.jobs': 'Ҷойҳои корӣ',
  'chats.auto': 'авто',
  'chats.edited': 'таҳрир шуд',
  'chats.emptyTitle': 'Ба мағоза нависед',
  'chats.emptyText':
      'Дар бораи молҳо, тӯҳфаҳо ё бонусҳо пурсед — дар вақти корӣ ҷавоб медиҳем.',
  'chats.toList': 'Ба ҳамаи чатҳо',
  'chats.cardButtons': 'Ҷавобҳо',
  'chats.cardDone': 'Ҷавоби шумо: {answer}',
  'store.write': 'Навиштан',

  // Подарок ко дню рождения и «Мои подарки»
  'gifts.title': 'Тӯҳфаи зодрӯз',
  'gifts.myTitle': 'Тӯҳфаҳои ман',
  'gifts.hello': '{name}, зодрӯзатон муборак!',
  'gifts.from': 'Аз {company}',
  'gifts.hidden': 'Барои шумо тӯҳфа ҳаст — санаи таваллудро тасдиқ кунед',
  'gifts.get': 'Гирифтани тӯҳфа',
  'gifts.checking': 'Ҳуҷҷат дар санҷиш аст — ҷавоб ба чати мағоза меояд',
  'gifts.toChat': 'Ба чат гузаштан',
  'gifts.or': 'ё',
  'gifts.until': 'То {date} дохил · {left} монд',
  'gifts.leftDays': '{d} рӯз {h} соат',
  'gifts.leftHours': '{h} соат {m} дақ.',
  'gifts.notStarted': 'Тӯҳфа {date} соати 00:00 фаъол мешавад',
  'gifts.showCode': 'Ин рамзро ба кассир нишон диҳед',
  'gifts.codeRenew': 'Рамзи нав пас аз {s} сония',
  'gifts.optAmount': '−{amount} ҳангоми чек аз {min}',
  'gifts.optAmountAny': '−{amount} аз маблағи чек',
  'gifts.optItem': 'Ҳангоми фармоиш аз {min}',
  'gifts.optItemFree': 'Ройгон',
  'gifts.replace': 'Ба {bonus} бонус иваз кардан',
  'gifts.replaceFrom': 'Аз {date} метавонед тӯҳфаро ба {bonus} бонус иваз кунед',
  'gifts.replace1Title': 'Тӯҳфаро ба {bonus} бонус иваз мекунед?',
  'gifts.replace1Text': 'Тӯҳфа бекор мешавад, бонусҳо фавран ба ҳисоб меоянд.',
  'gifts.replace1Yes': 'Ҳа, иваз кунед',
  'gifts.replace2Title': 'Ростӣ иваз мекунед?',
  'gifts.replace2Text': 'Пас аз иваз тӯҳфаро баргардондан мумкин нест.',
  'gifts.replace2Yes': 'Иваз кардан',
  'gifts.replacedToast': '+{bonus} бонус ба ҳисоб омад',
  'gifts.used': 'Тӯҳфа гирифта шуд',
  'gifts.usedAt': '{date}, {terminal}',
  'gifts.replaced': 'Тӯҳфа ба бонус иваз шуд',
  'gifts.expired': 'Мӯҳлати тӯҳфа гузашт',
  'gifts.cancelled': 'Тӯҳфа бекор шуд',
  'gifts.empty': 'Ҳоло тӯҳфа нест',
  'gifts.emptyText': 'Ба зодрӯз дар ин ҷо тӯҳфа аз мағоза пайдо мешавад',
  'gifts.off': 'Тӯҳфаҳои зодрӯз ҳоло дастрас нестанд',
  'gifts.past': 'Тӯҳфаҳои пешина',
  'gifts.codePaused':
      'Рамзи тӯҳфаи шахсӣ кушода аст — дар як вақт танҳо як рамз кор мекунад',
  'gifts.certCode': 'Рамзи сертификатро нишон диҳед',
  'home.giftOpen': 'Тӯҳфаро кушоед',

  // Личные подарки
  'pgift.title': 'Тӯҳфаҳои шахсӣ',
  'pgift.sent': 'Дар мағоза интизори шумост',
  'pgift.picked': 'Гирифта шуд {date}',
  'pgift.pickedShort': 'Гирифта шуд',
  'pgift.expired': 'Мӯҳлати гирифтан гузашт',
  'pgift.cancelled': 'Мағоза бекор кард',
  'pgift.until': 'То {date} (ҳамон рӯз ҳам) гиред',
  'pgift.size': 'андозаи {size}',
  'pgift.show': 'Рамзро ба кассир нишон диҳед',
  'pgift.hide': 'Пинҳон кардани рамз',

  // Код, оплата, настройки и история
  'code.gift': 'Тӯҳфаи зодрӯзро истифода баред',
  'code.giftHint':
      'Агар чек мувофиқ бошад, касса тӯҳфаро истифода мебарад: {opts}',
  'pay.gift': 'Тӯҳфаи зодрӯз −{amount}',
  'pay.giftMin': 'Тӯҳфа аз {amount} амал мекунад',
  'pay.giftLocked': 'Тӯҳфа татбиқ шуд. Онро кассир бекор карда метавонад',
  'pay.giftRow': 'Тӯҳфаи зодрӯз',
  'settings.greetings': 'Табрикот',
  'settings.greetingsHint': 'Табрикот танҳо ба чати мағоза меояд',
  'history.type.bday_alt': 'Бонус ба ҷои тӯҳфа',
  'history.type.job_bonus': 'Бонус барои кор',
  'history.type.job_ref_bonus': 'Бонус барои даъват ба кор',

  // Проверка паспорта
  'passport.title': 'Акси шиноснома',
  'passport.consent': 'Ба коркарди маълумоти шахсӣ розӣ ҳастам.',
  'passport.more': 'Муфассал',
  'passport.camera': 'Сурат гирифтан',
  'passport.gallery': 'Аз галерея',
  'passport.sent': 'Акс барои санҷиш фиристода шуд',
  'passport.nameRequired': 'Насаби худро дар профил нависед.',
  'passport.toProfile': 'Кушодани профил',
  'passport.notImage': 'Акси шиноснома лозим аст',
  'passport.hint': 'Тамоми саҳифа, бе шуоъ, дар ҷои равшан',
  'passport.shoot': 'Сурат гирифтан',
  'passport.send': 'Фиристодан',
  'passport.retake': 'Аз нав',
  'passport.close': 'Пӯшидани камера',
  'passport.noCamera':
      'Ба камера дастрасӣ нест. Шиносномаро бо камераи телефон сурат гиред.',
  'passport.openCamera': 'Кушодани камераи телефон',

  // Исправить дату рождения
  'bdate.title': 'Ислоҳи санаи таваллуд',
  'bdate.text':
      'Санаи таваллудро айнан мисли шиноснома нависед: рӯз, моҳ ва сол.',
  'bdate.day': 'Рӯз',
  'bdate.month': 'Моҳ',
  'bdate.year': 'Сол',
  'bdate.save': 'Сабт кардан',
  'bdate.invalid': 'Чунин сана нест — рӯз, моҳ ва солро санҷед',
  'bdate.issued': 'Тӯҳфа кушода шуд!',
  'bdate.issuedText':
      'Сана тасдиқ шуд. Тӯҳфа дар «Тӯҳфаҳои ман» Шуморо интизор аст.',
  'bdate.toGifts': 'Тӯҳфаҳои ман',
  'bdate.fixed': 'Сана ислоҳ шуд. Шуморо {date} интизорем!',
  'bdate.done': 'Хуб',

  // Правовой экран обработки фото паспорта
  'legal.passportTitle': 'Коркарди акси шиноснома',
  'legal.passport1':
      'Акси шиноснома танҳо барои санҷиши санаи таваллуд ҳангоми додани тӯҳфаи зодрӯз лозим аст.',
  'legal.passport2':
      'Барои хондани маълумот акс ба Google (Gemini) фиристода мешавад.',
  'legal.passport3':
      'Акс бо рамз нигоҳ дошта мешавад ва баъди 30 рӯз нест карда мешавад.',
  'legal.passport4':
      'Баъди санҷиш дар ПАЙК танҳо санаи таваллуд ва натиҷаи санҷиш мемонад.',
  'legal.passport5':
      'Розигиро дар чати мағоза бо як паём бозпас гирифтан мумкин аст.',
  'legal.passportDraft':
      'Матни пешакӣ — нусхаи ниҳоиро ҳуқуқшинос омода мекунад.',
};
