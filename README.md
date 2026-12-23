# Камера → LED-панель 64×64 на FPGA

Плата Sipeed Tang Primer 25K Dock (GW5A-LV25MG121NC1/I0), камера OV5640 (PMOD-DVP), светодиодная панель 64×64 через PMOD-HUB75E. Код на Verilog.

## Что в репозитории

```
main/          итоговый проект: камера + мультфильм
preparation/   этапы подготовки, из которых он вырос
  01_panel_test/     тест цветов панели
  02_camera_id/      чтение ID камеры OV5640
  03_camera_video/   видео с камеры без мультфильма
```

Главное лежит в `main/`. Папки `preparation/` нужны только как история и для отладки отдельных частей.

## Управление

- Камера и мультфильм переключаются коротким нажатием S2.
- S1 (удерживать) включает тестовые полосы камеры.
- Если вся панель залита одним цветом, камера не готова: синий, настройка; красный, камера не отвечает; жёлтый, неверный ID; пурпурный, нет PCLK; голубой, нет полного кадра.

## Сборка в Gowin

1. Gowin FPGA Designer Education 1.9.11.03. Создать проект для `GW5A-LV25MG121NC1/I0`.
2. Добавить файлы из `main/`: `cam_top.v`, `cam_regs.v`, `cam_top.cst`, `cam_top.sdc` и три файла `cartoon_*.hex`. Файлы `.hex` должны лежать в папке проекта.
3. Верхний модуль: `top`.
4. Project → Configuration → Dual-Purpose Pin: включить «Use SSPI as regular IO» и «Use CPU as regular IO» (вывод E2 нужен под тактовый сигнал).
5. Запустить Synthesize, Place & Route и получить `.fs`.

## Прошивка

В Gowin Programmer:

- Проверка: SRAM Program, после выключения питания пропадает.
- Постоянная запись: Operation `exFlash Erase, Program 5A` (External Flash Mode), start address `0x000000`. После этого плата стартует от одного питания.

## Свой мультфильм

```
pip install pillow numpy
python main/tools/gif2hex.py anim.gif 24
```

Получатся `cartoon_top.hex`, `cartoon_bot.hex`, `cartoon_pal.hex`. Положить их в `main/` (и в папку проекта Gowin) и пересобрать. Число кадров должно совпадать с параметром `NFRAMES` в `main/cam_top.v`. `python main/tools/make_demo.py` рисует демонстрационную анимацию.

## Симуляция (Icarus Verilog)

Из папки `main/`:

```
iverilog -g2012 -o sim_cam sim/tb_cam.v cam_top.v cam_regs.v && vvp sim_cam
iverilog -g2012 -o sim_cartoon sim/tb_cartoon.v cam_top.v cam_regs.v && vvp sim_cartoon
```

Этапы подготовки собираются так же: в каждой папке свой `top.v` (или `cam_top.v`), `.cst` и `sim/tb.v`. Разные этапы в один проект Gowin не добавлять.
