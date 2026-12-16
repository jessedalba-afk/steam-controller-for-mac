import os,sys,subprocess,tempfile,plistlib,hashlib,time
from pathlib import Path
from dmgbuild import build_dmg
from ds_store import DSStore
if len(sys.argv)!=3: raise SystemExit("Usage: python3 Release/dmg.py 'Steam Controller for Mac.app' 'Output.dmg'")
source=Path(__file__).absolute().parent
app=Path(sys.argv[1]).absolute()
target=Path(sys.argv[2]).absolute()
name="Steam Controller for Mac"
if not app.is_dir() or app.is_symlink() or app.name!=name+'.app' or target.suffix!='.dmg': raise SystemExit("Unexpected input or output name")
if target.exists() or target.is_symlink(): raise SystemExit("Please choose a new output name.")
if not target.parent.is_dir() or app in target.parents: raise SystemExit("Invalid output directory.")
def run(*args):
    return subprocess.check_output([str(v) for v in args])
def sparkle_links(a):
    # Only the versioned links shipped in the pinned Sparkle framework are valid.
    framework=a/'Contents'/'Frameworks'/'Sparkle.framework'
    links={framework/'Versions'/'Current':'B'}
    names=('Headers','Modules','PrivateHeaders','Resources','Sparkle','Updater.app','Autoupdate','XPCServices')
    links.update({framework/n:'Versions/Current/'+n for n in names})
    for link,expected in links.items():
        if not link.is_symlink() or os.readlink(link)!=expected:
            raise SystemExit('Missing or unexpected Sparkle link: '+str(link))
        link.resolve(strict=True).relative_to((framework/'Versions'/'B').resolve(strict=True))
    return links
def validate(a):
    links=sparkle_links(a)
    for f in a.rglob('*'):
        if f.is_symlink() and f not in links:
            raise SystemExit('Unexpected link inside app: '+str(f))
        if f.suffix.lower() in ('.pkg','.zip','.dmg','.command') or 'helper' in f.name.lower():
            raise SystemExit('Unexpected item inside app: '+str(f))
    run('/usr/bin/codesign','--verify','--deep','--strict',a)
    info=plistlib.loads((a/'Contents/Info.plist').read_bytes())
    if info['CFBundleExecutable']!=name or info['CFBundleIdentifier']!='local.dalba.SteamControllerMac': raise SystemExit('Unexpected application identity')
    return {str(f.relative_to(a)):hashlib.sha256(f.read_bytes()).digest()
            for f in a.rglob('*') if not f.is_symlink() and f.is_file()}
checksums=validate(app)
if not __debug__: raise SystemExit("Run without -O so all verification checks are enabled.")
icon=app/'Contents'/'Resources'/(name+'.icns')
if not icon.is_file(): raise SystemExit("Missing application artwork.")
locations={app.name:(164,203),'Applications':(508,203)}
with tempfile.TemporaryDirectory(dir=target.parent,prefix='.pack-') as tmp:
    base=Path(tmp)
    for ratio, filename in [(1,'graphite.png'), (2,'graphite@2x.png')]:
        run('/usr/bin/swift',source/'Artwork.swift',ratio,base/filename)
    config=dict(files=[str(app)], symlinks={'Applications':'/Applications'},
        icon_locations=locations, icon=str(icon),
        background=str(base/'graphite.png'), default_view='icon-view', icon_size=120, text_size=13,
        window_rect=((184,144),(672,392)), show_toolbar=False, show_status_bar=False,
        show_sidebar=False, show_pathbar=False, show_tab_view=False,
        format='UDZO', filesystem='HFS+', grid_spacing=105, size='32m', shrink=False)
    output=base/'Controller.dmg'
    build_dmg(str(output),name,settings=config,detach_retries=5)
    run('/usr/bin/hdiutil','verify',output)
    info=plistlib.loads(run('/usr/sbin/diskutil','image','attach','--plist','--nobrowse','--readOnly',output))
    nodes=info['system-entities']
    disk=nodes[0]['dev-entry']
    try:
        root=Path(next(n['mount-point'] for n in nodes if n.get('mount-point')))
        assert {f.name for f in root.iterdir() if not f.name.startswith('.')}==set(locations)
        assert os.readlink(root/'Applications')=='/Applications'
        assert validate(root/app.name)==checksums
        assert (root/'.background.tiff').is_file()
        assert (root/'.VolumeIcon.icns').read_bytes()==icon.read_bytes()
        with DSStore.open(str(root/'.DS_Store'),'r') as db:
            assert all(tuple(db[n]['Iloc'])==xy for n,xy in locations.items())
            bwsp=db['.']['bwsp']
            icvp=db['.']['icvp']
            assert bwsp['WindowBounds']=='{{184, 144}, {672, 392}}'
            assert not bwsp['ShowSidebar'] and not bwsp['ShowToolbar']
            assert icvp['backgroundType']==2 and icvp['backgroundImageAlias']
            assert icvp['iconSize']==120 and icvp['textSize']==13
        print('Verified signed app bytes, Applications link, custom icon, retina background and Finder positions.')
    finally:
        for _ in range(6):
            if subprocess.run(['/usr/sbin/diskutil','eject',disk],stdout=subprocess.DEVNULL).returncode==0:break
            time.sleep(1)
        else:raise SystemExit('Please eject the test image '+disk)
        print('Detached '+disk)
    os.link(output,target)
print(target, target.stat().st_size, 'bytes')
print('SHA256', hashlib.sha256(target.read_bytes()).hexdigest())
