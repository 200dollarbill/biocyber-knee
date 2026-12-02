"""Builds the knee report (.docx) in the format of report/example/template.docx.

Usage (from KneeJointModel/report):  python3 build_report.py
Inputs : example/template.docx (format), data/*.csv (numbers), figures/*.png,
         screens/*.png
Output : Knee_Joint_Parameter_Identification_Report.docx

The template's cover page, page setup, numbering, fonts and paragraph
formatting are reused; only the content is new.
"""
import csv
import re
import struct
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape

HERE = Path(__file__).parent
TEMPLATE = HERE / "example" / "template.docx"
OUT = HERE / "Knee_Joint_Parameter_Identification_Report.docx"
DATA = HERE / "data"

NS = ('xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"')

FONT = ('<w:rFonts w:ascii="Times New Roman" w:cs="Times New Roman" '
        'w:eastAsia="Times New Roman" w:hAnsi="Times New Roman"/>')
MFONT = ('<w:rPr><w:rFonts w:ascii="Cambria Math" w:cs="Cambria Math" '
         'w:eastAsia="Cambria Math" w:hAnsi="Cambria Math"/>'
         '<w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr>')
SPACING = '<w:spacing w:after="{after}" w:before="0" w:line="276" w:lineRule="auto"/>'


# ---------------------------------------------------------------- data
def rows(name):
    with (DATA / name).open() as f:
        return list(csv.DictReader(f))


def fnum(x, nd=2):
    return f"{float(x):.{nd}f}"


# ---------------------------------------------------------------- runs
def rpr(bold=False, italic=False, vert=None):
    v = f'<w:vertAlign w:val="{vert}"/>' if vert else ""
    return (f'<w:rPr>{FONT}<w:b w:val="{int(bold)}"/><w:bCs w:val="{int(bold)}"/>'
            f'<w:i w:val="{int(italic)}"/><w:iCs w:val="{int(italic)}"/>'
            f'<w:color w:val="000000"/><w:sz w:val="24"/><w:szCs w:val="24"/>{v}</w:rPr>')


def run(text, bold=False, italic=False, vert=None):
    return f'<w:r>{rpr(bold, italic, vert)}<w:t xml:space="preserve">{escape(text)}</w:t></w:r>'


TOKEN = re.compile(r"(\*\*.+?\*\*|\*.+?\*|_\{.+?\}|\^\{.+?\})")


def runs(text, bold=False):
    """Mini markup: **bold**, *italic*, _{sub}, ^{sup}."""
    out = []
    for part in TOKEN.split(text):
        if not part:
            continue
        if part.startswith("**"):
            out.append(run(part[2:-2], bold=True))
        elif part.startswith("*"):
            out.append(run(part[1:-1], bold=bold, italic=True))
        elif part.startswith("_{"):
            out.append(run(part[2:-1], bold=bold, vert="subscript"))
        elif part.startswith("^{"):
            out.append(run(part[2:-1], bold=bold, vert="superscript"))
        else:
            out.append(run(part, bold=bold))
    return "".join(out)


# ---------------------------------------------------------------- blocks
BODY = []
FIG_RELS = []          # (rid, target, src path)


def para(text):
    BODY.append('<w:p><w:pPr>' + SPACING.format(after=160) +
                '<w:ind w:left="357" w:right="0" w:firstLine="0"/><w:jc w:val="both"/></w:pPr>'
                + runs(text) + '</w:p>')


def chapter(num, title, first=False):
    pb = "" if first else '<w:pageBreakBefore w:val="1"/>'
    for i, t in enumerate([f"CHAPTER {num}", title]):
        BODY.append('<w:p><w:pPr><w:keepNext w:val="1"/>' + (pb if i == 0 else "") +
                    SPACING.format(after=0) +
                    '<w:ind w:left="720" w:right="0" w:hanging="720"/><w:jc w:val="center"/></w:pPr>'
                    + run(t, bold=True) + '</w:p>')
    BODY.append('<w:p><w:pPr><w:keepNext w:val="1"/>' + SPACING.format(after=0) +
                '<w:jc w:val="center"/></w:pPr></w:p>')


def section(num_id, title):
    BODY.append('<w:p><w:pPr><w:keepNext w:val="1"/><w:numPr><w:ilvl w:val="1"/>'
                f'<w:numId w:val="{num_id}"/></w:numPr>' + SPACING.format(after=160) +
                '<w:ind w:left="567" w:right="0" w:hanging="567"/><w:jc w:val="left"/></w:pPr>'
                + run(title, bold=True) + '</w:p>')


def caption(label, text, table=False):
    keep = '<w:keepNext w:val="1"/>' if table else ""
    BODY.append('<w:p><w:pPr>' + keep + SPACING.format(after=80 if table else 160) +
                '<w:jc w:val="center"/></w:pPr>' + run(label, bold=True) +
                runs(" " + text) + '</w:p>')


def png_size(path):
    b = Path(path).read_bytes()[:24]
    return struct.unpack(">II", b[16:24])


def drawing(path, width_emu):
    rid = f"rIdK{len(FIG_RELS) + 1}"
    target = f"media/knee{len(FIG_RELS) + 1}.png"
    FIG_RELS.append((rid, target, path))
    w, h = png_size(path)
    cx, cy = int(width_emu), int(width_emu * h / w)
    n = 200 + len(FIG_RELS)
    return ('<w:r><w:rPr/><w:drawing><wp:inline distB="0" distT="0" distL="0" distR="0">'
            f'<wp:extent cx="{cx}" cy="{cy}"/><wp:effectExtent b="0" l="0" r="0" t="0"/>'
            f'<wp:docPr id="{n}" name="Figure {n}"/><a:graphic><a:graphicData '
            'uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic>'
            f'<pic:nvPicPr><pic:cNvPr id="{n}" name="knee{n}.png"/><pic:cNvPicPr preferRelativeResize="0"/>'
            f'</pic:nvPicPr><pic:blipFill><a:blip r:embed="{rid}"/><a:stretch><a:fillRect/></a:stretch>'
            f'</pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="{cx}" cy="{cy}"/></a:xfrm>'
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData>'
            '</a:graphic></wp:inline></w:drawing></w:r>')


def figure(paths, label, text, width_cm=12.8, stack=False):
    """One picture, or several side by side (stack=True: below each other)."""
    if isinstance(paths, (str, Path)):
        paths = [paths]
    w = width_cm * 360000 / (1 if stack else len(paths))
    sep = '<w:r><w:br/></w:r>' if stack else run("  ")
    inner = sep.join(drawing(p, w) for p in paths)
    BODY.append('<w:p><w:pPr><w:keepNext w:val="1"/>' + SPACING.format(after=60) +
                '<w:jc w:val="center"/></w:pPr>' + inner + '</w:p>')
    caption(label, text)


TBL_PR = ('<w:tblPr><w:tblStyle w:val="Table1"/><w:tblW w:w="7904" w:type="dxa"/>'
          '<w:jc w:val="left"/><w:tblInd w:w="367" w:type="dxa"/><w:tblBorders>'
          + "".join(f'<w:{s} w:color="000000" w:space="0" w:sz="4" w:val="single"/>'
                    for s in ["top", "left", "bottom", "right", "insideH", "insideV"])
          + '</w:tblBorders><w:tblLayout w:type="fixed"/><w:tblLook w:val="0400"/></w:tblPr>')


def cell(text, width, bold=False, align="center", keep=True):
    k = '<w:keepNext w:val="1"/>' if keep else ""
    return (f'<w:tc><w:tcPr><w:tcW w:w="{width}" w:type="dxa"/></w:tcPr><w:p><w:pPr>{k}'
            + SPACING.format(after=0) + f'<w:jc w:val="{align}"/></w:pPr>'
            + runs(text, bold=bold) + '</w:p></w:tc>')


def table(label, text, header, body, widths=None):
    caption(label, text, table=True)
    n = len(header)
    widths = widths or [7904 // n] * n
    widths[-1] = 7904 - sum(widths[:-1])
    grid = "".join(f'<w:gridCol w:w="{w}"/>' for w in widths)
    xml = f'<w:tbl>{TBL_PR}<w:tblGrid>{grid}</w:tblGrid>'
    xml += ('<w:tr><w:trPr><w:cantSplit w:val="1"/><w:tblHeader w:val="1"/></w:trPr>'
            + "".join(cell(h, w, bold=True) for h, w in zip(header, widths)) + '</w:tr>')
    for ri, r in enumerate(body):
        last = ri == len(body) - 1
        xml += ('<w:tr><w:trPr><w:cantSplit w:val="1"/></w:trPr>'
                + "".join(cell(str(c), w, keep=not last) for c, w in zip(r, widths)) + '</w:tr>')
    BODY.append(xml + '</w:tbl>')
    BODY.append('<w:p><w:pPr>' + SPACING.format(after=160) + '</w:pPr></w:p>')


def code(lines):
    ps = "".join('<w:p><w:pPr>' + SPACING.format(after=0) + '<w:jc w:val="left"/></w:pPr>'
                 + run(ln) + '</w:p>' for ln in lines.strip("\n").split("\n"))
    BODY.append(f'<w:tbl>{TBL_PR}<w:tblGrid><w:gridCol w:w="7904"/></w:tblGrid>'
                '<w:tr><w:trPr><w:cantSplit w:val="1"/></w:trPr><w:tc><w:tcPr>'
                f'<w:tcW w:w="7904" w:type="dxa"/></w:tcPr>{ps}</w:tc></w:tr></w:tbl>')
    BODY.append('<w:p><w:pPr>' + SPACING.format(after=160) + '</w:pPr></w:p>')


# ---------------------------------------------------------------- math (OMML)
def ctrl(tag):
    return f'<m:{tag}Pr><m:ctrlPr>{MFONT}</m:ctrlPr></m:{tag}Pr>'


def R(t, plain=False):
    sty = '<m:rPr><m:sty m:val="p"/></m:rPr>' if plain else ""
    return f'<m:r>{sty}{MFONT}<m:t xml:space="preserve">{escape(t)}</m:t></m:r>'


def T(t):  # upright text (function names, units, words)
    return R(t, plain=True)


def FR(num, den):
    return f'<m:f>{ctrl("f")}<m:num>{num}</m:num><m:den>{den}</m:den></m:f>'


def SUB(base, sub):
    return f'<m:sSub>{ctrl("sSub")}<m:e>{base}</m:e><m:sub>{sub}</m:sub></m:sSub>'


def SUP(base, sup):
    return f'<m:sSup>{ctrl("sSup")}<m:e>{base}</m:e><m:sup>{sup}</m:sup></m:sSup>'


def SUBSUP(base, sub, sup):
    return (f'<m:sSubSup>{ctrl("sSubSup")}<m:e>{base}</m:e><m:sub>{sub}</m:sub>'
            f'<m:sup>{sup}</m:sup></m:sSubSup>')


def P(inner, l="(", r=")"):
    return (f'<m:d><m:dPr><m:begChr m:val="{l}"/><m:endChr m:val="{r}"/>'
            f'<m:ctrlPr>{MFONT}</m:ctrlPr></m:dPr><m:e>{inner}</m:e></m:d>')


def ACC(base, ch):
    return (f'<m:acc><m:accPr><m:chr m:val="{ch}"/><m:ctrlPr>{MFONT}</m:ctrlPr></m:accPr>'
            f'<m:e>{base}</m:e></m:acc>')


def DOT(b):
    return ACC(b, "̇")


def DDOT(b):
    return ACC(b, "̈")


def SUM(body, sub="i"):
    return (f'<m:nary><m:naryPr><m:chr m:val="∑"/><m:supHide m:val="1"/>'
            f'<m:ctrlPr>{MFONT}</m:ctrlPr></m:naryPr><m:sub>{R(sub)}</m:sub><m:sup/>'
            f'<m:e>{body}</m:e></m:nary>')


def E(x):
    return SUP(T("e"), x)


def eq(*parts):
    BODY.append('<w:p><w:pPr>' + SPACING.format(after=60) + '<w:jc w:val="center"/></w:pPr>'
                '<m:oMathPara><m:oMathParaPr><m:jc m:val="center"/></m:oMathParaPr><m:oMath>'
                + "".join(parts) + '</m:oMath></m:oMathPara></w:p>')


th, thd, thdd = R("θ"), DOT(R("θ")), DDOT(R("θ"))
phi1, phi2 = SUB(R("φ"), R("1")), SUB(R("φ"), R("2"))
k = {i: SUB(R("k"), R(str(i))) for i in range(1, 5)}
tau_p = SUB(R("τ"), R("p"))
E1 = SUB(R("E"), R("1"))
E2 = SUB(R("E"), R("2"))
half_l = FR(R("l"), R("2"))
grav = R("m g ") + P(half_l) + T(" sin ") + th


def dfd(a, b):
    return FR(R("∂") + a, R("∂") + b)


# ================================================================ content
real = rows("real_summary.csv")
alpha_rows = rows("alpha_study.csv")
grad = rows("gradcheck.csv")
steps = rows("stepsize.csv")
guess = rows("initial_guess.csv")
corr = rows("correlation.csv")
trials = rows("trials.csv")
I_val = 1.932 * 0.517 ** 2 / 3

# ---- Chapter I
chapter("I", "FUNDAMENTAL THEOREMS", first=True)

section(1, "The Knee Joint and the Pendulum Test")
para("The knee is a hinge joint between the thigh and the shank. When no muscle is active, the joint "
     "still resists movement, because ligaments, the joint capsule and the passive parts of the muscles "
     "stretch and rub as the joint turns. These passive properties matter clinically: spasticity and "
     "rigidity both show up as abnormal passive resistance, and a model of a limb is only useful for "
     "simulating movement or functional electrical stimulation if its passive torque is right [1], [2].")
para("The pendulum test measures these properties with no special machine [3]. The subject sits with the "
     "thigh supported and horizontal, the examiner lifts the shank until the leg is almost straight, and "
     "then lets go. The shank swings down under gravity, overshoots, and oscillates with decreasing "
     "amplitude until it settles. The knee angle is recorded during the swing. Picture 1.1 shows the angle "
     "convention of the assignment: θ_{knee} is 0° when the leg is straight and grows as the knee bends.")
figure(HERE / "screens/assign_knee_angle.png", "Picture 1.1",
       "Knee angle convention of the pendulum test, from the assignment sheet [1].", width_cm=7.5)
para("The swing depends on gravity, on the mass and inertia of the shank and foot, and on the passive "
     "torque of the joint. Gravity and inertia can be estimated from body measurements, so the shape of "
     "the swing carries information about the passive torque. Finding the passive parameters that make a "
     "model swing like the measured leg is a parameter identification problem, which is the subject of "
     "this assignment.")

section(1, "Passive Joint Torque")
para("The assignment models the passive torque as a damper plus two exponential springs [1]:")
eq(tau_p, R(" = −c"), thd, R(" + "), k[1], E(R("−") + k[2] + P(th + R("−") + phi1)),
   R(" − "), k[3], E(k[4] + P(th + R("−") + phi2)))
para("The first term is viscous damping, which opposes the angular velocity. The second term grows "
     "quickly when θ falls below φ_{1} and acts as a soft stop at one end of the range. The third term "
     "grows quickly when θ rises above φ_{2} and acts as a soft stop at the other end. Between the two "
     "stops both exponential terms are small, so the joint is loose in the middle of its range and stiff "
     "near its limits, which is how a real knee behaves [2]. The minus sign of the third term is written "
     "out so that it always pushes the joint back from φ_{2}.")

section(1, "Parameter Identification by Least Squared Error")
para("Picture 1.2 shows the general scheme. The same input drives the real system and a model. The "
     "difference between their outputs is squared, and an adaptation algorithm uses it to change the "
     "model parameters until the outputs agree [1].")
figure(HERE / "screens/assign_block_diagram.png", "Picture 1.2",
       "Model parameter identification scheme, from the assignment sheet [1].", width_cm=10)
para("The assignment introduces the method with a sine wave whose frequency f is unknown. The model "
     "output is y = sin 2πft, the error is e = x − y, and the objective is J = ½e^{2}. The chain rule gives "
     "the gradient, and the parameter moves a small step against it:")
eq(dfd(R("J"), R("f")), R(" = "), dfd(R("J"), R("e")), dfd(R("e"), R("y")), dfd(R("y"), R("f")),
   R(" = −e t "), T("cos "), R("2πft,     f ← f − "), SUB(R("μ"), R("k")), dfd(R("J"), R("f")))
para("The step size μ_{k} decays with the iteration number k, so that early steps are large and late "
     "steps settle the parameter:")
eq(SUB(R("μ"), R("k")), R(" = "), FR(SUB(R("μ"), R("0")), R("1 + ") + FR(R("k"), R("τ"))))
para("The knee problem uses exactly this scheme. The system is the subject's leg, the model is the "
     "equation of motion of Section 1.5, the parameters are the passive constants, and the error is the "
     "difference between the measured and simulated knee angles.")

section(1, "Objectives and Scope")
para("The assignment asks for five parts of a program [1]. The first is the motion equation of the "
     "knee joint with passive parameters. The second is the expression of the identification problem: "
     "the objective function and its gradients. The third is a simulation of the movement with fourth "
     "order Runge Kutta (RK4) integration and a visualization. The fourth is an optimization program "
     "that identifies the parameters, and the fifth is a program that integrates all of these.")
para("All five parts were built as one Lazarus program, KneeIdentification. It loads the pendulum test "
     "recording, simulates the swing with RK4, computes the exact gradient of the objective, adapts the "
     "parameters by gradient descent, and shows the leg in 3D with OpenGL. A headless test mode checks "
     "the numerical parts, and an export mode produced every number and plot in Chapter II.")

section(1, "Motion Equation of the Knee Joint")
para("During the pendulum test the thigh does not move and no muscle is active, so the shank and foot "
     "can be treated as a single rigid pendulum hanging from the knee. Picture 1.3 shows the "
     "three-segment leg model of the assignment; only the lower segment moves here.")
figure(HERE / "screens/assign_leg_model.png", "Picture 1.3",
       "Leg segment model and muscle model, from the assignment sheet [1].", width_cm=11)
para("Let θ be the angle of the shank from the vertical, so θ = 0 when the shank hangs straight down and "
     "θ = 90° when the leg is straight. The measured knee angle converts as θ = 90° − θ_{knee}. The shank "
     "and foot are modelled as a uniform rod of mass m and length l. Its moment of inertia about its centre "
     "of mass is ml^{2}/12, and the parallel axis theorem moves it to the knee [4]:")
eq(SUB(R("I"), R("o")), R(" = "), SUB(R("I"), R("g")), R(" + m"), SUP(P(half_l), R("2")), R(" = "),
   FR(R("m") + SUP(R("l"), R("2")), R("12")), R(" + "), FR(R("m") + SUP(R("l"), R("2")), R("4")),
   R(" = "), FR(R("m") + SUP(R("l"), R("2")), R("3")))
para("Gravity acts at the centre of mass, l/2 below the knee, and gives a torque of mg(l/2) sin θ that "
     "pulls the shank towards the vertical. Newton's second law for rotation then gives the equation of "
     "motion:")
eq(SUB(R("I"), R("o")), thdd, R(" = "), tau_p, R(" − "), grav, R("      ⇒      "), thdd, R(" = f"),
   P(th + R(", ") + thd + R(", p")), R(" = "), FR(tau_p + R(" − ") + grav, SUB(R("I"), R("o"))))
para("Table 1.1 lists the constants. The mass and the fixed passive constants come from the earlier knee "
     "model of the course. The length is that of the shank plus foot, because the foot swings with the "
     "shank.")
table("Table 1.1", "Model constants and their meaning.", ["Symbol", "Value", "Meaning"], [
    ["m", "1.932 kg", "Mass of shank and foot"],
    ["l", "0.517 m", "Length of shank and foot"],
    ["I_{o}", f"{I_val:.4f} kg·m^{{2}}", "Moment of inertia about the knee, ml^{2}/3"],
    ["g", "9.8 m/s^{2}", "Gravitational acceleration"],
    ["φ_{1}, φ_{2}", "−10°, 75°", "Angles where the two exponential stops begin"],
    ["k_{3}, k_{4}", "10.5 N·m, 21.8 1/rad", "Extension stop, fixed (Section 1.6)"],
    ["c, k_{1}, k_{2}", "identified", "Damping and flexion stop, found by the program"],
], widths=[1500, 2300, 4104])
para("The model appears in the program as two short functions:")
code("""
function PassiveTorque(Th, Om: Double; const P: TParams): Double;
begin
  Result := -P[0] * Om
            + P[1] * Exp(-P[2] * (Th - PHI1))
            - K3_FIXED * Exp(K4_FIXED * (Th - PHI2));
end;

  { inside Deriv }
  I := Inertia(B);                    { m*l^2/3 }
  dS[0] := Om;
  dS[1] := (-P[0] * Om + P[1] * E1 - K3_FIXED * E2
            - B.M * G_ACC * (B.L / 2) * Sin(Th)) / I;
""")
para("P[0], P[1] and P[2] are c, k_{1} and k_{2}. E1 and E2 are the two exponentials, computed once and "
     "reused by the gradient terms of Section 1.7.")

section(1, "Identifiability of the Passive Parameters")
para("Not every constant in the torque law can be found from a swing. The first exponential term can be "
     "rewritten as:")
eq(k[1], E(R("−") + k[2] + P(th + R("−") + phi1)), R(" = "),
   P(k[1] + E(k[2] + phi1)), E(R("−") + k[2] + th))
para("Any change in φ_{1} is cancelled exactly by a matching change in k_{1}, so no measurement can "
     "separate them. The same is true of φ_{2} and k_{3}. The angles φ_{1} and φ_{2} were therefore fixed. "
     "The extension stop, k_{3} and k_{4}, is only large near and above φ_{2} = 75° from the vertical, and "
     "the shank passes through that region only in the first few samples of each trial, so the data say "
     "almost nothing about it. In a five "
     "parameter trial fit k_{3} fell to its lower bound and k_{4} drifted to arbitrary values. Both were "
     "fixed, and the program identifies the three parameters p = (c, k_{1}, k_{2}).")

section(1, "Objective Function and Gradients")
para("The measured angle θ_{m} is known at the sample times t_{i}. The error at each sample and the "
     "objective function follow the least squared error form:")
eq(SUB(R("e"), R("i")), R(" = "), SUB(R("θ"), R("m")), P(SUB(R("t"), R("i"))), R(" − θ"),
   P(SUB(R("t"), R("i"))), R(",          J = "), FR(R("1"), R("2")), SUM(SUP(SUB(R("e"), R("i")), R("2"))))
para("Unlike the sine example, the model output θ(t) has no formula; it comes out of an integration. The "
     "chain rule still applies, and the hard factor is the sensitivity s_{p} = ∂θ/∂p:")
eq(dfd(R("J"), R("p")), R(" = "), SUM(dfd(R("J"), SUB(R("e"), R("i"))) + dfd(SUB(R("e"), R("i")), R("θ"))
                                      + dfd(R("θ"), R("p"))),
   R(" = −"), SUM(SUB(R("e"), R("i")) + SUB(R("s"), R("p")) + P(SUB(R("t"), R("i")))))
para("Differentiating the equation of motion with respect to p, and swapping the order of the time and "
     "parameter derivatives, gives a differential equation for each sensitivity. With v_{p} = ∂θ̇/∂p:")
eq(SUB(DOT(R("s")), R("p")), R(" = "), SUB(R("v"), R("p")), R(",          "),
   SUB(DOT(R("v")), R("p")), R(" = "), dfd(R("f"), th), SUB(R("s"), R("p")), R(" + "),
   dfd(R("f"), thd), SUB(R("v"), R("p")), R(" + "), dfd(R("f"), R("p")))
para("The partial derivatives of f follow directly from Section 1.5, with E_{1} = e^{−k2(θ−φ1)} and "
     "E_{2} = e^{k4(θ−φ2)}:")
eq(dfd(R("f"), th), R(" = "), FR(R("−") + k[1] + k[2] + E1 + R(" − ") + k[3] + k[4] + E2 +
                                 R(" − m g ") + P(half_l) + T(" cos ") + th, SUB(R("I"), R("o"))),
   R(",          "), dfd(R("f"), thd), R(" = −"), FR(R("c"), SUB(R("I"), R("o"))))
eq(dfd(R("f"), R("c")), R(" = −"), FR(thd, SUB(R("I"), R("o"))), R(",     "),
   dfd(R("f"), k[1]), R(" = "), FR(E1, SUB(R("I"), R("o"))), R(",     "),
   dfd(R("f"), k[2]), R(" = −"), FR(k[1] + P(th + R("−") + phi1) + E1, SUB(R("I"), R("o"))))
para("The three sensitivities start at zero, because the initial angle does not depend on the "
     "parameters. They are integrated together with θ and θ̇ as one state vector of eight values, so a "
     "single simulation gives both J and its exact gradient. In the program the gradient is summed at "
     "each sample inside the simulation loop:")
code("""
E := Tr.Theta[k] - S[0];             { e_i }
SumE2 := SumE2 + Sqr(E);
if WithSens then
  for i := 0 to NPAR - 1 do
    Result.Grad[i] := Result.Grad[i] - E * S[2 + i];   { -e_i * s_p }
""")

section(1, "Runge Kutta Integration and Step Size")
para("The state y = (θ, θ̇, s_{c}, s_{k1}, s_{k2}, v_{c}, v_{k1}, v_{k2}) is advanced with the classic "
     "fourth order Runge Kutta method [5]. Four slopes are taken in each step of size h:")
yn = SUB(R("y"), R("n"))
eq(SUB(R("K"), R("1")), R(" = F"), P(yn), R(",   "), SUB(R("K"), R("2")), R(" = F"),
   P(yn + R(" + ") + FR(R("h"), R("2")) + SUB(R("K"), R("1"))), R(",   "),
   SUB(R("K"), R("3")), R(" = F"), P(yn + R(" + ") + FR(R("h"), R("2")) + SUB(R("K"), R("2"))),
   R(",   "), SUB(R("K"), R("4")), R(" = F"), P(yn + R(" + h") + SUB(R("K"), R("3"))))
eq(SUB(R("y"), R("n+1")), R(" = "), yn, R(" + "), FR(R("h"), R("6")),
   P(SUB(R("K"), R("1")) + R(" + 2") + SUB(R("K"), R("2")) + R(" + 2") + SUB(R("K"), R("3")) +
     R(" + ") + SUB(R("K"), R("4"))))
para("The local error is of order h^{5} and the global error of order h^{4}. Two things limit the step. "
     "First, the data are sampled about every 0.047 s, and the simulated angle is needed at exactly "
     "those times. Second, the k_{3} term is very stiff near full extension: at the hold angle of the "
     "first trial (6.9°) its slope ∂f/∂θ is about −2.9·10^{4} s^{−2}, a natural frequency near 170 rad/s. "
     "RK4 is only stable while h times this frequency stays below about 2.8, which gives a limit of "
     "roughly 0.016 s while the shank is that close to full extension. The trials used here start at "
     "15° and move away from the stop, so they never reach that region, but a step that is safe only "
     "because of where the trial starts would be fragile. The program integrates with h = 0.001 s; "
     "every sample time in the recording is a whole number of milliseconds, so each sample falls "
     "exactly on an integration step. Section 2.4 tests this choice.")
code("""
Deriv(S, P, B, WithSens, K1);
for j := 0 to n do Tmp[j] := S[j] + 0.5 * h * K1[j];
Deriv(Tmp, P, B, WithSens, K2);
for j := 0 to n do Tmp[j] := S[j] + 0.5 * h * K2[j];
Deriv(Tmp, P, B, WithSens, K3);
for j := 0 to n do Tmp[j] := S[j] + h * K3[j];
Deriv(Tmp, P, B, WithSens, K4);
for j := 0 to n do
  S[j] := S[j] + h / 6 * (K1[j] + 2 * K2[j] + 2 * K3[j] + K4[j]);
""")

section(1, "Optimization Program")
para("Each iteration k simulates the whole trial with sensitivities, then moves every parameter against "
     "its gradient with its own decaying step size, as in Section 1.3:")
eq(SUB(R("p"), R("j")), R(" ← "), T("max"), P(SUB(R("p"), R("j")) + R(" − ") + SUB(R("μ"), R("j,k")) +
                                             dfd(R("J"), SUB(R("p"), R("j"))) + R(", ") + SUP(R("10"), R("−4"))),
   R(",          "), SUB(R("μ"), R("j,k")), R(" = "),
   FR(SUB(R("μ"), R("j,0")), R("1 + ") + FR(R("k"), R("τ"))))
para("The three parameters differ in scale by more than an order of magnitude, so one shared μ would be "
     "too large for one parameter and too small for another. Near the minimum J is close to a quadratic "
     "whose curvature in the direction of p_{j} is about Σs_{j}^{2}. The program therefore starts each "
     "parameter with the step:")
eq(SUB(R("μ"), R("j,0")), R(" = "), FR(R("α"), SUM(SUP(SUB(R("s"), R("j")), R("2")) + P(SUB(R("t"), R("i"))))))
para("with α = 0.05 and τ = 1000. Σs_{j}^{2} ignores the coupling between the parameters and the "
     "nonlinearity of the model, so it overestimates how far a full step can safely go; with α = 0.5 "
     "every run on the measured data diverged (Section 2.7). These values are only defaults; the user "
     "can edit every μ_{0}. The "
     "parameters are kept above 10^{−4} so the springs and the damper stay physical. A run stops when "
     "the user presses Stop, when 2000 iterations are reached, or when J changes by less than one part "
     "in a million for 20 iterations in a row. If a simulation fails, or J grows more than ten times in "
     "one iteration, the step is treated as divergent: the parameters go back to the last values that "
     "gave an accepted J and the run stops with a message.")
code("""
R := SimulateTrial(Tr, P, B, True);          { J and dJ/dp at P }
if (not R.Ok) or (R.J > 10 * PrevJ) then
begin
  P := LastGood;                             { restore and stop }
  Exit(osDiverged);
end;
LastGood := P;
for i := 0 to NPAR - 1 do
  P[i] := Max(P[i] - MuAt(Mu0[i], Tau, K) * R.Grad[i], PARAM_MIN);
""")

section(1, "Program Structure")
para("The program has two units. KneeData.pas reads the recording and splits it into trials. A trial "
     "starts at the first sample where the knee angle has risen to 15° or more, and keeps 10 s of data "
     "from there. The initial angle is the measured angle at that sample, and the initial velocity is "
     "estimated from its two neighbours by a central difference. The trial does not start at the hold "
     "point, where the leg is at rest, because the examiner does not let go at once: the hand still "
     "supports the leg for about 0.2 s after the drop starts, which a model released from rest cannot "
     "follow. The rest of the program is in unit1.pas, organised in the sections "
     "MODEL, INTEGRATOR, SIMULATION / OBJECTIVE, OPTIMIZER, SELF-TEST, UI and RENDER.")
para("The numerical routines are plain procedures and do not depend on the window. This is what lets "
     "the same code run in three ways: in the window, in a self-test mode that checks the data loading, "
     "the model, the gradient and the optimizer and reports the number of failures, and in an export "
     "mode that writes the experiments of Chapter II to files. Simulation and display are also kept "
     "apart. One iteration simulates the whole 10 s trial, which is 10 000 RK4 steps, in a few "
     "milliseconds; a timer runs ten iterations between chart updates, and the 3D view replays a "
     "finished simulation at the speed of the recording.")

# ---- Chapter II
chapter("II", "RESULTS AND ANALYSIS")

section(2, "The Program")
para("Picture 2.1 shows the program after the first trial was loaded and the parameters identified for "
     "it were recalled and simulated. The top row holds the actions: Load Data, the trial selector, "
     "Simulate, Start Identification, Check Gradient, Save Params and Recall Params. The left side holds "
     "the parameters with their step sizes μ_{0}, the body constants and the optimizer settings. On the "
     "right, the 3D view shows the model shank in white and the measured shank as a transparent red "
     "copy, and the tabs below show the angles, the objective J, the parameter history and the gradient "
     "check.")
figure(HERE / "screens/gui_main.png", "Picture 2.1",
       "The program after loading trial 1 and simulating the parameters identified for it.", width_cm=14.5)

section(2, "Measured Data and Trial Segmentation")
para("The recording has two columns, time in seconds and knee angle in degrees, sampled about every "
     "0.047 s for 55.8 s. Picture 2.2 shows it. The leg was dropped three times; each time the knee is "
     "held near full extension (5° to 8°), released, swings past its resting angle to about 110°, and "
     "settles near 73°. The dashed boxes mark the trials found by the program, and Table 2.1 lists them. "
     "Each trial starts 0.19 s to 0.23 s after the leg begins to leave the hold angle, when the knee "
     "passes 15°; by then it is already moving at about 2 to 2.7 rad/s.")
figure(HERE / "screens/gui_recording.png", "Picture 2.2",
       "The whole recording (red), drawn by a small Lazarus viewer that uses the program's data unit. The "
       "dashed boxes are the three trials.", width_cm=14)
table("Table 2.1", "Trials found in the recording.",
      ["Trial", "Hold (°)", "Start (s)", "End (s)", "Samples", "θ_{knee,0} (°)", "θ̇_{0} (rad/s)"],
      [[r["trial"], fnum(r["hold_knee_deg"]), fnum(r["start_s"], 3), fnum(r["end_s"], 3), r["samples"],
        fnum(r["theta0_knee_deg"]), fnum(r["omega0_rad_s"])] for r in trials],
      widths=[850, 1100, 1150, 1150, 1100, 1350, 1204])
para("The three trials look almost the same. The first swing reaches 110.1°, 112.3° and 109.1°, and "
     "each oscillation lasts about 1.03 s. This repeatability is what makes it reasonable to expect the "
     "same passive parameters from all three.")

section(2, "Gradient Validation")
para("A wrong sign or factor in the sensitivity equations would still give a gradient, just a wrong "
     "one, and the optimizer would then behave strangely for no visible reason. The analytic gradient "
     "was therefore compared with a central finite difference, in which each parameter is moved by one "
     "part in a million and the trial is simulated twice. Table 2.2 shows the result for trial 1 at the "
     "default initial guess and at a second point.")
table("Table 2.2", "Analytic and numerical gradient of J, trial 1.",
      ["Point (c, k_{1}, k_{2})", "Parameter", "Analytic ∂J/∂p", "Numerical ∂J/∂p", "Rel. error"],
      [[r["point"], r["param"].replace("k1", "k_{1}").replace("k2", "k_{2}"),
        f"{float(r['analytic']):.6g}", f"{float(r['numeric']):.6g}", f"{float(r['relerr']):.1e}"]
       for r in grad], widths=[1800, 1450, 1700, 1700, 1254])
para("The two agree to between 10^{−8} and 10^{−10}, which is the accuracy of the finite difference "
     "itself. The sensitivity equations are correct. Picture 2.3 shows what the sensitivities look like "
     "along the first trial at the initial guess. Damping matters most while the shank is moving fast, "
     "so s_{c} is largest during the first swings, about 0.94 rad per unit at 0.47 s, and dies out as "
     "the leg comes to rest. k_{1} and k_{2} set the resting angle, so their sensitivities build up and "
     "stay. The two curves have different shapes: s_{k1} peaks at 0.70 s, while s_{k2} changes sign and "
     "peaks at 1.45 s. Parameters whose sensitivities differ in shape can be told apart by the data, "
     "which Section 2.7 confirms.")
figure([HERE / "figures/xl_sens_angle.png", HERE / "figures/xl_sens_curves.png"], "Picture 2.3",
       "Model angle (top) and the three sensitivities (bottom), trial 1 at the initial guess.",
       width_cm=9.6, stack=True)

section(2, "Integration Step Size")
para("To check the step size, trial 1 was integrated for 10 s from its start state (15.8°, "
     "θ̇_{0} = −2.07 rad/s) at the initial guess, with several steps, and compared with a reference run "
     "at h = 0.0001 s. Table 2.3 and Picture 2.4 give the largest difference over the 10 s.")
table("Table 2.3", "Largest angle error over 10 s for each step size.",
      ["Step h (s)", "Largest error (°)"],
      [[r["h"], f"{float(r['max_err_deg']):.2e}"] for r in steps],
      widths=[3950, 3954])
figure(HERE / "figures/xl_stepsize.png", "Picture 2.4",
       "Largest error against step size. The program uses h = 0.001 s.",
       width_cm=10)
para("Every step is stable here, because the trial starts below the stiff region of Section 1.8. A step "
     "close to the sampling interval, h = 0.05 s, leaves an error of 0.04°, which is small next to the "
     "fit error but far too large for a gradient check that compares differences of one part in a "
     "million. From 0.01 s down, the error falls by about 16 times for every halving of h, as expected "
     "of a fourth order method. At the chosen h = 0.001 s it is 7.7·10^{−8}°. One iteration then takes "
     "10 000 steps, which is still only a few milliseconds.")

section(2, "Synthetic Recovery Test")
para("Before using real data, the whole identification chain was tested on a problem with a known "
     "answer. Trial 1 was simulated with c = 0.2, k_{1} = 2.0 and k_{2} = 1.0, and the simulated angles "
     "replaced the measured ones. Identification then started from c = 0.25, k_{1} = 1.6 and "
     "k_{2} = 1.3. Picture 2.5 shows the result.")
figure([HERE / "figures/xl_recovery_J.png", HERE / "figures/xl_recovery_p.png"], "Picture 2.5",
       "Synthetic recovery: objective (left) and parameters divided by their true values (right).",
       width_cm=14)
para("J falls steadily on a logarithmic scale, from 0.54 to below 10^{−12} after 274 iterations, and "
     "all three parameters are at their true values after about 100 iterations. The run stopped after "
     "840 iterations, when J had reached the limit of double precision (about 10^{−29}). The model, the gradient, the step sizes "
     "and the update rule work together as intended: when the model can describe the data, the program "
     "finds its parameters.")

section(2, "Identification on the Measured Trials")
para("Each measured trial was then identified with the program defaults: start at the 15° crossing "
     "with the measured velocity, initial guess c = 0.5, k_{1} = 1, k_{2} = 0.5, α = 0.05 and τ = 1000. "
     "Table 2.4 lists the results.")
table("Table 2.4", "Identification of the measured trials with the program defaults.",
      ["Trial", "Iterations", "J start", "J end", "RMS (°)", "c", "k_{1}", "k_{2}"],
      [[r["trial"], r["iterations"], fnum(r["J0"]), fnum(r["J"], 3), fnum(r["RMS_deg"]),
        fnum(r["c"], 3), fnum(r["k1"], 3), fnum(r["k2"], 3)] for r in real],
      widths=[850, 1300, 1000, 950, 950, 950, 950, 954])
para("J falls by 16 to 26 times, and the RMS error ends between 2.17° and 2.76°. The three trials give "
     "almost the same parameters: c between 0.165 and 0.175 N·m·s/rad, k_{1} between 2.37 and 2.48 N·m "
     "and k_{2} between 1.19 and 1.24 1/rad. Picture 2.6 shows that the identified model follows every "
     "oscillation of the measured leg, with the right period, the right decay and nearly the right "
     "resting angle (73.9° against 73.2° in trial 1). Most of the remaining error is in the first swing. "
     "The model overshoots it, reaching 115.8° at 0.47 s where the leg reaches 110.1° at 0.52 s, and "
     "then swings slightly too far back. A single viscous damper with a constant c has to fit the large "
     "first swing and the small late ones at once, and the initial velocity is only an estimate from "
     "two samples, so a small error there is expected.")
figure([HERE / f"screens/gui_fit_trial{t}.png" for t in (1, 2, 3)], "Picture 2.6",
       "Angle chart of the program after identification of trial 1 (top), trial 2 (middle) and trial 3 "
       "(bottom). Red: measured, blue: identified model.", width_cm=11.5, stack=True)
para("Picture 2.7 shows how the runs got there. The RMS error falls from about 11° to below 3° in the "
     "first 100 iterations and then levels off, and the runs stop by the convergence rule after 304 to "
     "347 iterations. The program's parameter chart for trial 1 divides each parameter by its initial "
     "guess. c falls to 0.35 of its initial value. k_{2} first dips to about half and then climbs, while "
     "k_{1} rises steadily, and both end at about 2.37 times their initial values, so their lines "
     "overlap at the end.")
figure([HERE / "figures/xl_history_rms.png", HERE / "screens/gui_params_trial1.png"], "Picture 2.7",
       "RMS error for the three trials (top) and the program's parameter chart for trial 1 (bottom). "
       "Red: c, blue: k_{1}, green: k_{2}.", width_cm=11.5, stack=True)

section(2, "Effect of the Initial Guess and Parameter Correlation")
para("If the result is the true best fit, other starting points should lead to it as well. Table 2.5 "
     "repeats trial 1 from four initial guesses.")
table("Table 2.5", "Trial 1 identified from different initial guesses, program defaults otherwise.",
      ["Initial (c, k_{1}, k_{2})", "Iterations", "Status", "RMS (°)", "c", "k_{1}", "k_{2}"],
      [[f"({float(r['c0']):g}, {float(r['k1_0']):g}, {float(r['k2_0']):g})", r["iterations"], r["status"],
        fnum(r["RMS_deg"], 3), fnum(r["c"], 4), fnum(r["k1"], 3), fnum(r["k2"], 3)]
       for r in guess], widths=[1700, 1350, 1150, 950, 900, 900, 954])
para("Three of the four starts end at the same point: RMS 2.760°, c = 0.1751, k_{1} = 2.373 and "
     "k_{2} = 1.187, to three or four digits. The fourth start is the guess of last year's knee model, "
     "c = 10, k_{1} = 6.1, k_{2} = 5.9. Its damping is about 60 times the value found here, and the run "
     "diverged after 83 iterations; the program restored the last good parameters, which gave 8.59° RMS. "
     "Table 2.6 gives the correlation of the sensitivities at the trial 1 result, computed from "
     "Σs_{i}s_{j}.")
table("Table 2.6", "Correlation of the sensitivities at the trial 1 result.",
      ["", "c", "k_{1}", "k_{2}"],
      [[r["param"].replace("k1", "k_{1}").replace("k2", "k_{2}"), fnum(r["c"], 3), fnum(r["k1"], 3),
        fnum(r["k2"], 3)] for r in corr], widths=[1900, 2000, 2000, 2004])
para("All correlations are below 0.04 in size, so each parameter changes the swing in its own way and "
     "the data fix all three. This is why the different starts agree. Table 2.7 shows the effect of the "
     "step-size factor α of Section 1.9, for last year's guess and the program's guess on all three "
     "trials.")
table("Table 2.7", "Effect of the initial guess and of α on the three trials.",
      ["Initial (c, k_{1}, k_{2})", "α", "Trial", "Iterations", "Status", "RMS (°)"],
      [[r["guess"], r["alpha"], r["trial"], r["iterations"], r["status"], fnum(r["RMS_deg"])]
       for r in alpha_rows], widths=[2100, 900, 900, 1300, 1400, 1304])
para("Only the program's guess with α = 0.05 converges on every trial. With α = 0.5 every run diverged "
     "within 51 iterations. Last year's guess diverged at both values of α, because its large damping "
     "starts the search far from the minimum, where the curvature estimate Σs_{j}^{2} is a poor guide.")

# ---- Chapter III
chapter("III", "CONCLUSION")
section(3, "Conclusion and Limitations")
para("The first objective was the motion equation of the knee joint. The shank and foot were modelled as "
     "a uniform rod swinging from the knee, with moment of inertia ml^{2}/3, gravity torque "
     "mg(l/2) sin θ and the passive torque −cθ̇ + k_{1}e^{−k2(θ−φ1)} − k_{3}e^{k4(θ−φ2)}. Because k_{1} "
     "and φ_{1} (and k_{3} and φ_{2}) cannot be separated, and the extension stop is hardly excited, the "
     "identified parameters were reduced to c, k_{1} and k_{2}.")
para("The second objective was the expression of the identification problem. The objective is "
     "J = ½Σe_{i}^{2}, and its exact gradient is −Σe_{i}s_{p}(t_{i}), where the sensitivities s_{p} are "
     "integrated together with the motion. The analytic gradient agreed with a finite difference to "
     "better than 10^{−7}.")
para("The third objective was the simulation with RK4 and a visualization. The program integrates at "
     "h = 0.001 s, so that every sample falls on a step and the integration error, 7.7·10^{−8}°, is far "
     "below the fit error; a step near the data interval would also be unstable if the leg started in "
     "the stiff extension stop. The 3D view replays the model and the measured shank side by side.")
para("The fourth and fifth objectives were the optimization program and its integration. Gradient "
     "descent with the decaying step μ_{k} = μ_{0}/(1 + k/τ) recovered known parameters exactly in a "
     "synthetic test. On the measured trials, started at the 15° crossing with the measured velocity, it "
     "fitted the swing to an RMS error of 2.17° to 2.76° and gave consistent parameters: "
     "c ≈ 0.17 N·m·s/rad, k_{1} ≈ 2.4 N·m and k_{2} ≈ 1.2 1/rad. Three different initial guesses led to "
     "the same result, and the parameters are almost uncorrelated there.")
para("The work has three main limitations. First, the start of each trial relies on an estimated "
     "velocity and on the assumption that the examiner's hand is gone by 15°. Second, the "
     "largest remaining error is in the first swing, which a constant viscous damper cannot fit "
     "together with the later, smaller swings. Third, plain gradient descent needs a reasonable initial "
     "guess and a conservative α: last year's guess, c = 10, k_{1} = 6.1, k_{2} = 5.9, diverged. A "
     "Gauss Newton step, which uses the full matrix Σs_{i}s_{j}, and a damping law that depends on "
     "velocity would be the natural next improvements.")

# ---- References
BODY.append('<w:p><w:pPr><w:keepNext w:val="1"/><w:pageBreakBefore w:val="1"/>' + SPACING.format(after=160)
            + '<w:ind w:left="720" w:right="0" w:hanging="720"/><w:jc w:val="center"/></w:pPr>'
            + run("REFERENCES", bold=True) + '</w:p>')
REFS = [
    ('[1] A. Arifin, "Knee joint model parameter identification, program development," assignment sheet, '
     'Biocybernetics, Dept. of Biomedical Engineering, ITS.', None),
    ('[2] R. Riener and T. Edrich, "Identification of passive elastic joint moments in the lower '
     'extremities," ', ('Journal of Biomechanics', ', vol. 32, no. 5, pp. 539–544, 1999.')),
    ('[3] R. Wartenberg, "Pendulousness of the legs as a diagnostic test," ',
     ('Neurology', ', vol. 1, pp. 18–24, 1951.')),
    ('[4] D. A. Winter, ', ('Biomechanics and Motor Control of Human Movement',
                           ', 4th ed. Hoboken, NJ, USA: Wiley, 2009.')),
    ('[5] W. H. Press, S. A. Teukolsky, W. T. Vetterling and B. P. Flannery, ',
     ('Numerical Recipes: The Art of Scientific Computing', ', 3rd ed. Cambridge, U.K.: Cambridge '
                                                           'University Press, 2007.')),
]
for first, rest in REFS:
    xml = run(first)
    if rest:
        xml += run(rest[0], italic=True) + run(rest[1])
    BODY.append('<w:p><w:pPr>' + SPACING.format(after=160) +
                '<w:ind w:left="425" w:right="0" w:hanging="425"/><w:jc w:val="left"/></w:pPr>'
                + xml + '</w:p>')


# ================================================================ assemble
def main():
    zin = zipfile.ZipFile(TEMPLATE)
    doc = zin.read("word/document.xml").decode("utf8")
    body_start = doc.index("<w:body>") + len("<w:body>")
    sect = doc.rindex("<w:sectPr")
    # cover page = template paragraphs up to and including the page break paragraph
    paras = re.findall(r"<w:p[ >].*?</w:p>", doc[body_start:sect], flags=re.S)
    cover = paras[:12]
    cover[1] = cover[1].replace("Assignment Project on Hodgkin Huxley Neuron Simulation",
                                "Assignment Project on Knee Joint Model Parameter Identification")
    assert "Knee Joint" in cover[1]
    new_doc = doc[:body_start] + "".join(cover) + "".join(BODY) + doc[sect:]

    rels = zin.read("word/_rels/document.xml.rels").decode("utf8")
    rels = re.sub(r'<Relationship [^>]*Target="media/fig1\d\d\.png"/>', "", rels)
    extra = "".join(f'<Relationship Id="{rid}" Type="http://schemas.openxmlformats.org/officeDocument/'
                    f'2006/relationships/image" Target="{tgt}"/>' for rid, tgt, _ in FIG_RELS)
    rels = rels.replace("</Relationships>", extra + "</Relationships>")

    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as zout:
        for item in zin.infolist():
            name = item.filename
            if name.endswith("/") or re.match(r"word/media/fig1\d\d\.png", name):
                continue
            if name == "word/document.xml":
                zout.writestr(name, new_doc)
            elif name == "word/_rels/document.xml.rels":
                zout.writestr(name, rels)
            elif name == "docProps/core.xml":
                continue
            else:
                zout.writestr(item, zin.read(name))
        for _, tgt, src in FIG_RELS:
            zout.write(src, "word/" + tgt)
    print("wrote", OUT, "with", len(FIG_RELS), "images")


if __name__ == "__main__":
    main()
