# Google Play listing — Space Adventures (com.maxsoft.spaceadventures)

Graphics: `python tools/play_store.py` → `store/play/` (see the script header).
Privacy policy: https://maxims.top/space/privacy.html (source `store/privacy.html`), account deletion: …/privacy.html#delete.
Category: Game → Simulation. Default language en-US, translation ru-RU. Promo video: https://youtu.be/IsX9w2upAhU

## en-US (default)

Title (≤30): Space Adventures

Short (≤80): Cockpit space sim: trade, fight pirates and jump between 100 star systems

Full:
Take the pilot's seat of a battered little Sparrow and make your fortune among the stars. Space Adventures is a classic cockpit space sim in the spirit of the great old trading games — buy low, sell high, hunt pirates and fly with friends in one shared galaxy.

🚀 100 STAR SYSTEMS
Ringed gas giants, ocean worlds, ice moons, asteroid belts and orbital stations, from the safe core to wild space. Charge the hyperdrive, dive into the tunnel and come out under a new sun.

🪐 LAND ON PLANETS
Dive into the atmosphere, follow the glowing gates and touch down at a spaceport: green valleys, deserts, ice, volcanoes and crystal plains. The autopilot can land for you.

💰 TRADE YOUR WAY UP
Every station has its own market: machinery is cheap where it is made and dear where it is needed. The market is shared online — when other pilots sell, prices move for everyone.

⚔️ DOGFIGHTS
Pirate raiders, interceptors and heavy hulks wait in the belts. Lock on, manage shields, engines and weapons, fire lasers and missiles and collect the bounty at the station.

👮 THE LAW BITES BACK
Attack a peaceful pilot in secure space and you are WANTED: a Confederation police squad warps in and pulls you out of cruise. Get shot down — and you are arrested.

🌌 PLAY TOGETHER
Fly in the same galaxy as your friends, see their ships with call signs, talk with ready-made phrases, team up against pirates and climb the leaderboards. Your pilot can move to another device with a code. Or play fully offline.

🛰️ A REAL COCKPIT
Dashboard instruments, radar, a docking computer that threads the rotating station slot, cruise drive, insurance and better ships at the shipyard.

• Touch controls made for phones, with optional gyro fine aim
• Android TV: plays with a gamepad (or just the TV remote)
• No ads, no in-app purchases
• English and Russian

Release notes (0.2.4): police arrest pilots who attack peaceful players; shared galaxy online; new cockpit and music.

## ru-RU

Title (≤30): Space Adventures

Short (≤80): Космосим из кабины пилота: торговля, бои с пиратами, 100 звёздных систем

Full:
Садитесь в кресло пилота потрёпанного «Воробья» и сколотите состояние среди звёзд. Space Adventures — классический космический симулятор из кабины, в духе великих старых космических торговых игр: покупайте дёшево, продавайте дорого, охотьтесь на пиратов и летайте с друзьями в одной общей галактике.

🚀 100 ЗВЁЗДНЫХ СИСТЕМ
Газовые гиганты с кольцами, планеты-океаны, ледяные луны, пояса астероидов и орбитальные станции — от мирного центра до дикого космоса. Зарядите гипердвигатель, нырните в туннель — и выходите под новым солнцем.

🪐 ПОСАДКА НА ПЛАНЕТЫ
Нырните в атмосферу, пройдите сквозь светящиеся ворота и сядьте в космопорте: зелёные долины, пустыни, льды, вулканы и кристальные равнины. Автопилот может посадить корабль сам.

💰 ТОРГОВЛЯ
На каждой станции свой рынок: машины дёшевы там, где их делают, и дороги там, где они нужны. Рынок общий для всех онлайн — когда другие пилоты продают, цены меняются у всех.

⚔️ БОИ
В поясах астероидов ждут пиратские рейдеры, перехватчики и тяжёлые «корыта». Захват цели, распределение энергии между щитами, двигателями и оружием, лазеры и ракеты — и награда за голову на станции.

👮 ЗАКОН СУРОВ
Напали на мирного пилота в защищённой системе — вы в розыске: рядом появляется наряд полиции Конфедерации и выдёргивает вас из маршевого режима. Сбили — вы арестованы.

🌌 ИГРАЙТЕ ВМЕСТЕ
Летайте с друзьями в одной галактике: их корабли видны с позывными. Общайтесь готовыми фразами, вместе бейте пиратов и поднимайтесь в рейтингах. Своего пилота можно перенести на другое устройство по коду. Или играйте полностью офлайн.

🛰️ НАСТОЯЩАЯ КАБИНА
Приборная панель, радар, компьютер стыковки, который проводит корабль во вращающийся шлюз станции, маршевый двигатель, страховка и новые корабли на верфи.

• Сенсорное управление для телефона, доводка прицела наклоном
• Android TV: играйте с геймпадом (или просто с пультом)
• Без рекламы и покупок
• Русский и английский язык

Release notes (0.2.4): полиция арестовывает пилотов, напавших на мирных игроков; общая галактика онлайн; новая кабина и музыка.

## Android TV

Play Console: Release > Advanced settings > Form factors > add Android TV, then the TV listing graphics:
TV banner `store/play/tv_banner_1280x720.png` (1280x720), TV screenshots — the same 1920x1080 `store/play/{en,ru}_N.png`.
The app bundle declares the TV launcher (Godot, show_in_android_tv), the 320x180 banner and "touchscreen not required"
(`store/android_tv/`, copied into the Gradle template by `tools/prepare_android_tv.ps1`).

Release notes (0.2.20) en: Gamepad and Android TV support: fly, fight, trade and use every menu with a controller.
Release notes (0.2.20) ru: Поддержка геймпада и Android TV: полёт, бои, торговля и все меню — с контроллера.

Release notes (0.2.62) en: Talk to other pilots with ready-made phrases: everybody reads them in their own language. A wider view from the cockpit and a handier button layout.
Release notes (0.2.62) ru: Общайтесь с другими пилотами готовыми фразами: каждый видит их на своём языке. Из кабины стало лучше видно, кнопки стоят удобнее.
