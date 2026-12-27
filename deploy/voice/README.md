# Голос заставки

`name.wav` и `line.wav` — фразы «Grim Spire.» и «Hold the line.», сказанные диктором Windows
(Microsoft David, через `System.Speech`, тон ниже на 20% и 15%). `intro.py` делает из них
`assets/audio/voice_intro.wav`: ниже тон, слой октавой ниже, насыщение, эхо зала, удар и гул.

```
blender -b --python deploy/voice/intro.py -- deploy/voice assets/audio/voice_intro.wav
```

Чтобы поменять слова, запиши новые фразы тем же диктором и запусти скрипт заново.
Название в записи звучит на 1,3 секунде: это число есть и в `scenes/ui/intro.gd`.
