# nightlights: the dropdown with both night sliders (screen warmth and
# keyboard glow). Left-click custom/bedtime or custom/kbdlight in waybar to
# open it. It's a GTK layer-shell surface, so it sits over windows under
# the bar like waybar does. See nightlights.py.
{ pkgs, ... }:

let
  nightlights = pkgs.python3Packages.buildPythonApplication {
    pname = "nightlights";
    version = "1";
    format = "other";
    src = ./nightlights.py;
    dontUnpack = true;

    nativeBuildInputs = [ pkgs.wrapGAppsHook3 pkgs.gobject-introspection ];
    buildInputs = [ pkgs.gtk3 pkgs.gtk-layer-shell ];
    dependencies = [ pkgs.python3Packages.pygobject3 ];

    installPhase = "install -Dm755 $src $out/bin/nightlights";

    # One wrapper with both the Python path and the GTK typelib path.
    dontWrapGApps = true;
    preFixup = ''makeWrapperArgs+=("''${gappsWrapperArgs[@]}")'';
  };
in
{
  home.packages = [ nightlights ];
}
