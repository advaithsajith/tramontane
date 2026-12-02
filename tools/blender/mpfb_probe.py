"""Prints where MPFB keeps user data and what services it offers (headless probe)."""
import bpy
import addon_utils

mods = [m.__name__ for m in addon_utils.modules() if "mpfb" in m.__name__]
print("PROBE modules", mods)
name = mods[0] if mods else None
if name:
    addon_utils.enable(name, default_set=True)
    import importlib
    loc = importlib.import_module(name + ".services.locationservice").LocationService
    print("PROBE user_home", loc.get_user_home())
    print("PROBE user_data", loc.get_user_data())
    print("PROBE sys_data", loc.get_mpfb_data())
    svc = importlib.import_module(name + ".services")
    import pkgutil
    print("PROBE services", [m.name for m in pkgutil.iter_modules(svc.__path__)])
