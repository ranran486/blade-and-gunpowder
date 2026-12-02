"""Tests for source allowlists, manifests, privacy, and licensed APK staging."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("package_public_release",Path(__file__).with_name("package_public_release.py"))
pack = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pack)

class PublicReleaseTests(unittest.TestCase):
    def setUp(self):
        scratch=Path(__file__).resolve().parents[1]/"builds/checks/public-package-fixtures"; scratch.mkdir(parents=True,exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(dir=scratch); self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)/"repo"; self.root.mkdir()
        self.target = Path(self.temp.name)/"stage"
        self.files = []
        for name,text in {
            "project.godot":'config_version=5\n[application]\nconfig/name="Test"\nconfig/version="0.29.24"\n',
            "export_presets.cfg":'[preset.0]\nplatform="Android"\n[preset.0.options]\nversion/code=66\npackage/unique_name="org.bladeandgunpowder.game"\n',
            "LICENSE":"MIT fixture", "README.md":"readme", "THIRD_PARTY_NOTICES.md":"notices",
            "core/sample.gd":"extends RefCounted\n", "assets/ui/symbols/play.svg":"<svg/>",
            "docs/public-build.md":"build", "third_party/ASSET_LICENSES.md":"asset terms"
        }.items(): self.put(name,text)
    def put(self,name,text):
        p=self.root/name; p.parent.mkdir(parents=True,exist_ok=True); p.write_text(text,encoding="utf-8"); self.files.append(name)
    def stage(self): return pack.stage_source(self.root,self.target,self.files)
    def test_source_excludes_local_assets_history_and_secrets(self):
        for name in ["assets/local_first_cut/body.png","docs/history/chat.md","work/private.txt","signing.keystore",".env"]: self.put(name,"private")
        self.stage()
        for name in self.files[-5:]: self.assertFalse((self.target/name).exists(),name)
        self.assertTrue((self.target/"core/sample.gd").exists())
    def test_gut_fonts_and_their_license_survive_source_packaging(self):
        self.put("addons/gut/fonts/AnonymousPro-Regular.ttf","font fixture")
        self.put("addons/gut/fonts/OFL.txt","OFL fixture")
        self.stage()
        self.assertTrue((self.target/"addons/gut/fonts/AnonymousPro-Regular.ttf").exists())
        self.assertTrue((self.target/"addons/gut/fonts/OFL.txt").exists())
    def test_source_line_endings_match_git_checkout_and_manifest(self):
        (self.root/"core/sample.gd").write_bytes(b"extends RefCounted\r\n")
        self.put(".gitattributes","* text=auto eol=lf\n*.ps1 text eol=crlf\n")
        self.stage()
        self.assertEqual((self.target/"core/sample.gd").read_bytes(),b"extends RefCounted\n")
        self.assertNotIn("eol=crlf",(self.target/".gitattributes").read_text())
    def test_public_configuration_has_six_costume_flag_and_separate_identity(self):
        self.stage()
        project=(self.target/"project.godot").read_text(encoding="utf-8")
        self.assertIn("original_costumes_only=true",project)
        self.assertIn('custom_user_dir_name="blade-and-gunpowder-public"',project)
        self.assertIn('package/unique_name="org.bladeandgunpowder.public"',(self.target/"export_presets.cfg").read_text(encoding="utf-8"))
        self.assertNotIn("original_costumes_only",(self.root/"project.godot").read_text(encoding="utf-8"))
    def test_symlink_and_traversal_are_rejected(self):
        with self.assertRaises(ValueError): pack.stage_source(self.root,self.target,self.files+["../leak.gd"])
        try: (self.root/"core/link.gd").symlink_to(self.root/"LICENSE")
        except OSError: return
        with self.assertRaises(ValueError): pack.stage_source(self.root,self.target,self.files+["core/link.gd"])
    def test_secret_in_otherwise_allowed_code_is_rejected(self):
        self.put("core/private.gd",'var token = "'+'ghp_'+'A'*36+'"')
        with self.assertRaises(ValueError): self.stage()
    def test_manifest_detects_modified_payload_and_zip_is_verified(self):
        self.stage(); self.assertGreater(pack.verify_snapshot(self.target),0)
        archive=Path(self.temp.name)/"source.zip"
        pack.archive_snapshot(self.target,archive); self.assertGreater(pack.verify_archive(archive),0)
        (self.target/"core/sample.gd").write_text("modified",encoding="utf-8")
        with self.assertRaises(ValueError): pack.verify_snapshot(self.target)
    def test_licensed_runtime_keeps_originals_and_removes_native_costume_sets(self):
        self.stage(); base=self.root/"assets/local_first_cut"; (base/"wardrobe/fc_0_0_0").mkdir(parents=True)
        (base/"wardrobe/fc_0_0_0/page-0.png").write_bytes(b"native")
        looks={}
        for ident in pack.ORIGINAL_IDS:
            (base/"wardrobe"/ident).mkdir(); (base/"wardrobe"/ident/"page-0.png").write_bytes(ident.encode())
            looks[ident]={"pages":[ident+"/page-0.png"],"frames":{}}
        looks["fc_0_0_0"]={"pages":["fc_0_0_0/page-0.png"],"frames":{}}
        (base/"wardrobe/catalog.json").write_text(json.dumps({"version":1,"looks":looks}),encoding="utf-8")
        (base/"body_spr_pstand.png").write_bytes(b"shared-body"); (base/"arm_variant.png").write_bytes(b"mixing-source")
        pack.add_licensed_runtime(self.root,self.target)
        public=self.target/"assets/local_first_cut"
        self.assertFalse((public/"wardrobe/fc_0_0_0").exists()); self.assertFalse((public/"arm_variant.png").exists())
        self.assertTrue((public/"body_spr_pstand.png").exists())
        self.assertEqual(set(json.loads((public/"wardrobe/catalog.json").read_text())["looks"]),set(pack.ORIGINAL_IDS))

if __name__ == "__main__": unittest.main()
