r"""plasTeX side of ``tnmath.sty``: formulas with tensor networks in the web version of a blueprint.

The formulas that follow a ``tntensors`` are one document with a page for each ``tnmath``, as in print.
LuaLaTeX sets it, draws the networks and checks the steps of the proofs; every page becomes an SVG, which
is as wide as its formula and shown as large as the text around it.  The names of the files are a hash of
the document and of everything that sets it, so an unchanged document is not set again.
"""
import hashlib
import os
import re
import subprocess
from functools import lru_cache
from html import escape
from pathlib import Path

from plasTeX import Command, VerbatimEnvironment
from plasTeX.PackageResource import PackageCss, PackageTemplateDir

HERE = Path(__file__).resolve().parent
TEX = HERE.parent / "tex"
PICTURES = "tnmath"                              # the folder of the pictures in the site
WORK = ".tnmath"                                 # and that of the documents, beside the blueprint
LABEL = re.compile(r"\\label\s*\{(eq:[^}]*)\}")   # an equation of the text, with its number; others have letters
CITED = re.compile(r"\\(?:eq)?ref\s*\{(eq:[^}]*)\}")
COMMENT = re.compile(r"(?<!\\)((?:\\\\)*)%.*\n?[ \t]*")   # with the end of its line, as TeX reads it


def ProcessOptions(options, document):  # plasTeX calls it when the package is loaded
    document.addPackageResource([PackageTemplateDir(path=HERE / "templates"), PackageCss(path=HERE / "tnmath.css")])
    document.userdata["tnmath"] = Formulas("", blueprint(document), document.context.labels)


def blueprint(document) -> Path:
    """The folder of the blueprint's sources."""
    return Path(document.userdata.get("working-dir", ".")).resolve()


@lru_cache
def setting(source: Path) -> bytes:
    """A hash of the files that decide how a document looks."""
    digest = hashlib.sha256()
    here = [HERE / "tnmath-document.tex", HERE / "tnmath.py"]
    for file in [*here, *sorted(f for folder in (source / "macros", TEX) for f in folder.rglob("*") if f.is_file())]:
        digest.update(file.read_bytes())
    return digest.digest()


def balanced(text: str) -> bool:
    """Is every brace closed, but for those in comments and behind a backslash?"""
    bare = re.sub(r"\\.", "", COMMENT.sub(r"\1", text))
    return bare.count("{") == bare.count("}")


def number(node) -> str:
    """The number of an equation as a text; a class of documents may set it with commands."""
    return getattr(node.ref, "textContent", node.ref)


class Formulas:
    """The formulas after one ``tntensors``, and the document that they are; ``labels`` are those of the text."""

    def __init__(self, tensors: str, source: Path, labels: dict) -> None:
        self.tensors, self.source, self.labels = tensors, source, labels
        self.formulas: list[str] = []

    def text(self) -> str:
        pages = "\n".join(self.formulas)
        own = set(LABEL.findall(pages))
        known = "".join(rf"\tnknown{{{label}}}{{{self.number(label)}}}" + "\n"
                        for label in dict.fromkeys(CITED.findall(pages)) if label not in own)
        return "\n".join([r"\input{tnmath-document}", self.tensors, r"\begin{document}", known + pages,
                          r"\end{document}", ""])

    def number(self, label: str) -> str:
        """The number of an equation of the text."""
        if label not in self.labels:
            raise RuntimeError(f"a formula with tensor networks cites {label}, which is not a label")
        return number(self.labels[label])

    @lru_cache
    def pictures(self, folder: Path) -> list[Path]:
        """The SVG files of the formulas in this folder; they are made if one is missing."""
        name = hashlib.sha256(setting(self.source) + self.text().encode()).hexdigest()[:16]
        files = [folder / f"{name}-{page}.svg" for page in range(1, len(self.formulas) + 1)]
        if not all(file.is_file() for file in files):
            folder.mkdir(parents=True, exist_ok=True)
            pdf = str(self.typeset(name))
            empty = margins(self.run("pdftoppm", "-gray", "-r", "72", pdf))
            for page, file in enumerate(files, 1):
                self.run("pdftocairo", "-svg", "-f", str(page), "-l", str(page), pdf, str(file))
                narrow(file, empty[page - 1])
        return files

    def typeset(self, name: str) -> Path:
        work = self.source / WORK
        work.mkdir(exist_ok=True)
        document = work / f"{name}.tex"
        document.write_text(self.text(), encoding="utf-8")
        lualatex = ("lualatex", "-interaction=nonstopmode", "-halt-on-error", f"-output-directory={work}")
        for _ in range(2):
            self.run(*lualatex, str(document))
            log = document.with_suffix(".log").read_text(encoding="utf-8", errors="replace")
            if not re.search("Rerun to get|undefined references", log):
                break  # otherwise the numbers of the equations are known the second time
        for sign, what in (("Package tenkz2 Warning", "a step of a proof does not follow, or a leg ends in front of a tensor"),
                           ("Overfull \\hbox", "a formula is wider than the text")):
            if sign in log:
                raise RuntimeError(f"{what}, see {document.with_suffix('.log')}")
        return document.with_suffix(".pdf")

    def run(self, *command: str) -> bytes:
        inputs = os.pathsep.join([str(self.source), str(HERE), f"{TEX}//", os.environ.get("TEXINPUTS", "")])
        done = subprocess.run(command, cwd=self.source, env=os.environ | {"TEXINPUTS": inputs}, timeout=600,
                              capture_output=True)
        if done.returncode:
            said = (done.stdout + done.stderr).decode(errors="replace")
            raise RuntimeError(f"{' '.join(command)} failed:\n{said[-3000:]}")
        return done.stdout


def margins(pages: bytes) -> list[int]:
    """How many points are empty on both sides of each page.  The pages are PGM pictures, a pixel for a point."""
    empty = []
    while pages:
        _, size, _, pages = pages.split(b"\n", 3)
        width, height = map(int, size.split())
        rows = [pages[i:i + width] for i in range(0, width * height, width)]
        empty.append(min(width - max(len(row.lstrip(b"\xff")), len(row.rstrip(b"\xff"))) for row in rows))
        pages = pages[width * height:]
    return empty


def narrow(file: Path, empty: int) -> None:
    """Cut that much off on both sides of a picture, but for a little air."""
    cut, text = max(empty - 2, 0), file.read_text(encoding="utf-8")
    sizes = re.search(r'width="([\d.]+)(?:pt)?" height="([\d.]+)(?:pt)?" viewBox="0 0 [\d.]+ [\d.]+"', text)
    width, height = float(sizes[1]) - 2 * cut, sizes[2]
    size = f'width="{width:g}" height="{height}" viewBox="{cut} 0 {width:g} {height}"'
    file.write_text(text.replace(sizes[0], size, 1), encoding="utf-8")


class Verbatim(VerbatimEnvironment):
    """An environment that is not read by plasTeX; ``read`` gets its text."""

    def invoke(self, tex):
        tokens = super().invoke(tex)
        if tokens:  # nothing at the end of the environment, and itself before its text at the beginning
            self.read("".join(tokens[1:]), tex)
        return tokens


class tntensors(Verbatim):
    """The tensors of the formulas that follow."""

    def read(self, text: str, tex) -> None:
        document = self.ownerDocument
        document.userdata["tnmath"] = Formulas(text, blueprint(document), document.context.labels)


class tnequation(Command):
    """An equation of the text in a formula: its number, and the place that a citation leads to."""

    counter = "equation"


class Formula:
    """What a display and a word of a sentence have in common: a page of the document, and its picture."""

    def add(self, before: str, text: str, after: str, tex) -> None:
        text = COMMENT.sub(r"\1", text)
        self.formula, self.all, self.equations = text.strip(), self.ownerDocument.userdata["tnmath"], []
        numbered = LABEL.sub(lambda label: rf"\tag{{{self.count(label[1], tex)}}}{label[0]}", text)
        self.all.formulas.append(before + numbered + after)
        self.page = len(self.all.formulas)

    def count(self, label: str, tex) -> str:
        """The number of the next equation, which gets this label."""
        equation = self.ownerDocument.createElement("tnequation")
        equation.parentNode = self
        equation.refstepcounter(tex)
        equation.postParse(tex)
        self.ownerDocument.context.label(label, equation)
        self.equations.append(equation)
        return number(equation)

    @property
    def image(self) -> str:
        """The picture in the page that is being written, which tells its source to those who do not see it."""
        site = blueprint(self.ownerDocument) / self.ownerDocument.config["files"]["directory"]
        file = self.all.pictures(site / PICTURES)[self.page - 1]
        node = self
        while node is not None and not getattr(node, "filename", None):
            node = node.parentNode
        page = site / (node.filename if node is not None else "")
        address = Path(os.path.relpath(file, page.parent if node is not None else site)).as_posix()
        width = re.search(r'width="([\d.]+)"', file.read_text(encoding="utf-8"))[1]
        return f'<img src="{escape(address)}" style="--points: {width}" alt="{escape(self.formula)}">'


class tnmath(Formula, Verbatim):
    """A display or a proof."""

    def read(self, text: str, tex) -> None:
        self.add(r"\begin{tnmath}", text, r"\end{tnmath}", tex)


class tninline(Formula, Command):
    """A formula within a sentence."""

    def invoke(self, tex):
        self.ownerDocument.context.push()
        self.ownerDocument.context.setVerbatimCatcodes()
        text = ""
        for token in tex.itertokens():
            text += token
            if token == "}" and balanced(text):
                break
        self.ownerDocument.context.pop()
        self.add(r"\tninline", text, "", tex)
