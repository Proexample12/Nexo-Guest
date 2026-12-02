"""NexoGest · herramientas/generar_hash.py

Genera el hash bcrypt de una contraseña para seg.UsuarioApp.
La contraseña se escribe sin mostrarse en pantalla y nunca se guarda.

Uso:
    py -3 -m pip install bcrypt        (una sola vez)
    py -3 herramientas/generar_hash.py

Luego pasar el hash al script 07a:
    sqlcmd ... -i sql\\07a_datos_corporativo.sql -v ConfirmarBorrado=SI HashClavePrueba=<hash>
"""
import getpass
import sys

import bcrypt


def main() -> int:
    clave = getpass.getpass("Contraseña de prueba (no se muestra): ")
    if len(clave) < 10:
        print("Usa al menos 10 caracteres.", file=sys.stderr)
        return 1
    if getpass.getpass("Repítela: ") != clave:
        print("No coinciden.", file=sys.stderr)
        return 1
    print(bcrypt.hashpw(clave.encode("utf-8"), bcrypt.gensalt(rounds=10)).decode("ascii"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
