# Голос заставки

`name.wav` и `line.wav` — фразы «Grim Spire.» и «Hold the line.», сказанные нейросетевым голосом
«norman» программы Piper (MIT; голос обучен на записях LibriVox, общественное достояние):

```
echo "Grim Spire." | piper.exe -m en_US-norman-medium.onnx --length_scale 1.2 --noise_scale 0.4 --noise_w 0.6 -f name.wav
```

`intro.py` делает из них `assets/audio/voice_intro.wav`: чуть ниже тон, слой октавой ниже,
эхо зала, удар и гул. Три числа в конце — тон, доля нижнего слоя, плотность. Пользователь выбрал
вариант «norman deep» с «киношными» слоями (последнее число — их сила, выбрал пользователь):

```
blender -b --python deploy/voice/intro.py -- deploy/voice assets/audio/voice_intro.wav 0.9 0.25 1.3 1.0
```

Голос «ryan» звучит лучше, но у него лицензия CC BY-NC-SA (только некоммерческое), поэтому не взят.
Голос «joe» в Piper 2023.11.14-2 не запускается.
Название в записи звучит на 1,3 секунде: это число есть и в `scenes/ui/intro.gd`.
