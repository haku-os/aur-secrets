# aur-secrets

CLI de la suite de secretos `age` del dúo `haku-os/aur-secrets`.

Subcomandos: `unlock`, `lock`, `test`, `rotate`. El bundle cifrado no vive en este repo.

```
aur-secrets --root <prefijo> --bundle <archivo.age> --staging <dir> lock|test|unlock
```

Staging de mantenimiento y descifrado: `/dev/shm`, con limpieza al salir.
SSH y `gh` se copian a `/etc/skel`. No se recrean enlaces de rclone ni carpetas `/z*`. No se aprovisiona Git.
