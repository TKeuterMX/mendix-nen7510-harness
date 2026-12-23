"""tools/dossier: write docs/nen7510-ontwikkeldossier.md, the design ("opzet") answer for the auditor.

Per in-scope control (tools/data/controls.json, derived from CONTROL-MAP.md): a 5W+H description (wie, wat, waar,
wanneer, waarom, hoe) filled from .nen7510-choices, the evidence pointer, and a Statement of Applicability snippet.
Frequencies come from the chosen profile (tools/data/profiles.json).
"""
import argparse
import os
import sys

sys.dont_write_bytecode = True  # keep tools/ clean (protected path, checked by hash)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nenlib as nl  # noqa: E402

ROLE_LABELS = {"owner_product": "Product owner", "owner_dev": "Ontwikkelteam / partner",
               "owner_security": "Security officer", "owner_privacy": "Privacy officer", "owner_management": "Directie"}
CHOICE_LABELS = {"ai_tool": "AI-tool", "model_access": "Modeltoegang", "hosting": "Hosting", "vcs_ci": "Code en CI",
                 "log_store": "Opslag inzagelog", "idp": "Identity provider", "anonymous": "Anonieme toegang",
                 "review": "Eerste review", "qsm": "QSM (add-on)", "profile": "Profiel", "rto": "RTO", "rpo": "RPO"}


def owner(choices, role):
    v = choices.get(role)
    if not v and role in ("owner_security", "owner_dev"):
        v = choices.get("owner")
    return "%s: %s" % (ROLE_LABELS.get(role, role), v or "_niet vastgelegd (zet %s in .nen7510-choices)_" % role)


def matches(cond, choices):
    return all(choices.get(k) in v for k, v in cond.items())


def apply_when(item, choices):
    enf, notes, status = list(item.get("enforcement", [])), [], item.get("status")
    for w in item.get("when", []):
        if matches(w["choice"], choices):
            enf = w.get("enforcement", enf)
            status = w.get("status", status)
            notes.append(w["note"])
    return enf, notes, status


def frequency(spec, choices, profiles):
    prof = choices.get("profile")
    def one(key):
        act = profiles["activities"].get(key, {"name": key})
        if prof not in profiles["profiles"]:
            return "%s: _kies eerst `profile` (klein, middel of ziekenhuis)_" % act["name"].lower()
        return "%s (voorstel, pas aan)" % profiles["profiles"][prof][key]["text"]
    out = []
    for part in spec.split("; "):
        pre, _, key = part.rpartition("profile:")
        out.append(pre + one(key) if key and "profile:" in part else part)
    return "; ".join(out)


def where(choices):
    vcs = {"github": "GitHub (pull requests, Actions)", "gitlab": "GitLab (merge requests, GitLab CI)",
           "azure-devops": "Azure DevOps (pull requests, Pipelines)",
           "team-server": "Mendix Team Server (geen CI; pre-push hook)"}.get(choices.get("vcs_ci"), "de git-repository")
    return vcs


def build(root, choices, controls, profiles):
    prof = choices.get("profile")
    L = []
    L.append("# NEN 7510-ontwikkeldossier\n")
    L.append("Gegenereerd door `tools/dossier` op %s uit `.nen7510-choices`, `tools/data/controls.json` en "
             "`tools/data/profiles.json`. Niet met de hand bewerken: pas de keuzes aan (via een pull request, tier "
             "*critical*) en genereer opnieuw.\n" % nl.today().isoformat())
    L.append("## Wat dit dossier wel en niet dekt\n")
    L.append("- **Wel:** hoe dit ontwikkelteam deze Mendix-app bouwt en wijzigt met AI, en welke NEN 7510-2-maatregelen "
             "het harnas daarbij afdwingt of aantoonbaar maakt (de *opzet*). Het *bestaan* toont het releasebewijs in "
             "`docs/releases/`, de *werking* over 6-12 maanden toont `tools/audit` (steekproef over git-historie en "
             "releases), de *verbetering* toont `tools/kwartaalrapport` met `docs/verbeteracties.md`.")
    L.append("- **Niet:** het ISMS van de organisatie (NEN 7510-1), de risicoanalyse, de volledige verklaring van "
             "toepasselijkheid, incidentbeheer, personeel, fysieke beveiliging, endpointbeheer en de pentest zelf. Die "
             "blijven bij de organisatie. De SoA-regels hieronder zijn bouwstenen voor de SoA van de organisatie, niet "
             "de SoA zelf.")
    L.append("- **Geen eigen logopslag:** git-historie, pull requests en reviews, CI-resultaten en het releasebewijs zijn "
             "de registratie. De inzagelog (NEN 7513) staat in `%s`.\n" % (choices.get("log_store") or "_log_store niet gekozen_"))
    L.append("## Keuzes\n")
    rows = [[CHOICE_LABELS.get(k, k), "`%s`" % v] for k, v in choices.items() if not k.startswith("owner")]
    rows += [[ROLE_LABELS.get(k, k), v] for k, v in choices.items() if k.startswith("owner")]
    L.append(nl.md_table(["Keuze", "Waarde"], rows) if rows else "_Geen `.nen7510-choices` gevonden: draai eerst `bin/setup`._")
    L.append("\nDe toelichting en wie elke keuze maakte staan in `keuzes.md`.\n")
    L.append("## Frequenties (profiel: %s)\n" % (profiles["labels"].get(prof, "_niet gekozen_")))
    if prof in profiles["profiles"]:
        L.append("Voorstel, pas aan in uw ISMS. Uitgevoerde controles legt u vast in `docs/logreview/*.csv` "
                 "(zie `tools/README.md`); `tools/kwartaalrapport` telt ze.\n")
        frows = []
        for key, act in profiles["activities"].items():
            frows.append([act["name"], profiles["profiles"][prof][key]["text"] + " (voorstel)",
                          owner(choices, act["owner"]), act["control"], "`%s`" % act["logtype"]])
        L.append(nl.md_table(["Activiteit", "Frequentie", "Wie", "Maatregel", "type in logreview-CSV"], frows))
    else:
        L.append("_Kies `profile=klein|middel|ziekenhuis` in `.nen7510-choices`; dan vult dit dossier de frequenties in._")
    labels = controls["enforcement_labels"]
    L.append("\n## Maatregelen in scope van het harnas (5W+H)\n")
    soa = []
    for c in controls["controls"]:
        enf, notes, _ = apply_when(c, choices)
        L.append("### %s %s\n" % (c["id"], c["name"]))
        L.append("*Vraag van de auditor:* %s\n" % c["question"])
        ai = choices.get("ai_tool")
        L.append("- **Wie:** %s%s." % ("; ".join(owner(choices, r) for r in c["owners"]),
                 "; de AI-agent (`%s`) bereidt voor, mensen beoordelen en keuren goed" % ai if ai and ai != "maia-only" else ""))
        L.append("- **Wat:** %s." % "; ".join(c["parts"]))
        L.append("- **Waar:** %s; %s." % (", ".join("`%s`" % e for e in c["evidence"]), where(choices)))
        L.append("- **Wanneer:** %s." % frequency(c["frequency"], choices, profiles))
        L.append("- **Waarom:** %s" % c["why"])
        L.append("- **Hoe (afdwinging):** %s." % "; ".join(labels.get(e, e) for e in enf))
        for n in notes:
            L.append("- **Let op:** %s" % n)
        L.append("- **Bewijs:** %s\n" % ", ".join("`%s`" % e for e in c["evidence"]))
        soa.append([c["id"], c["name"], "Ja", "Gedekt door het harnas (%s); %s" % (", ".join(enf), c["why"])])
    for o in controls["organisation_controls"]:
        _, notes, status = apply_when(o, choices)
        note = notes[-1] if notes and status == "nvt" else o["note"] + ("" if not notes else " " + " ".join(notes))
        if status == "nvt":
            soa.append([o["id"], o["name"], "Deels n.v.t.", note])
        elif status == "deels":
            soa.append([o["id"], o["name"], "Ja", "Deels harnas, deels organisatie: " + note])
        else:
            soa.append([o["id"], o["name"], "Ja", "Organisatie (ISMS): " + note])
    L.append("## Bouwstenen voor de verklaring van toepasselijkheid (SoA)\n")
    L.append("Neem deze regels over in de SoA van de organisatie en vul aan. \"Gedekt door het harnas\" betekent: voor "
             "het ontwikkelen en wijzigen van deze app.\n")
    L.append(nl.md_table(["Maatregel", "Naam", "Van toepassing", "Rechtvaardiging en invulling"], soa))
    L.append("\n## Hoe beantwoordt het team de auditvragen?\n")
    L.append(nl.md_table(["Auditvraag", "Antwoord", "Commando"], [
        ["Opzet: hoe is het geregeld?", "Dit dossier en `keuzes.md`", "`tools/dossier`"],
        ["Bestaan: is het ingericht?", "Releasebewijs per release", "`tools/audit releases --since <datum>`"],
        ["Werking: werkte het de hele periode?", "Steekproef over releases en wijzigingen",
         "`tools/audit steekproef --period <van>..<tot> --n 5`; `tools/audit changes --path critical`; `tools/audit ai`"],
        ["Integriteit van het bewijs", "Hashes in manifest.json en summary.md", "`tools/audit verify <versie>`"],
        ["Verbetering: leert de organisatie?", "Kwartaalrapport, verbeteracties, directiebeoordeling",
         "`tools/kwartaalrapport --quarter <JJJJQn>`"],
    ]))
    return "\n".join(L) + "\n"


def main(argv=None):
    ap = argparse.ArgumentParser(prog="tools/dossier", description="Write docs/nen7510-ontwikkeldossier.md (the design "
                                 "answer for NEN 7510 auditors) from .nen7510-choices and the control map.")
    ap.add_argument("--output", help="output file (default docs/nen7510-ontwikkeldossier.md)")
    ap.add_argument("--stdout", action="store_true", help="print instead of writing the file")
    a = ap.parse_args(argv)
    root = nl.project_root()
    choices = nl.read_choices(root)
    if not choices:
        print("dossier: no .nen7510-choices in %s; run bin/setup first (writing placeholders)" % root, file=sys.stderr)
    if choices and choices.get("profile") not in ("klein", "middel", "ziekenhuis"):
        print("dossier: choice 'profile' missing or unknown; frequencies stay open", file=sys.stderr)
    text = build(root, choices, nl.load_data("controls.json"), nl.load_data("profiles.json"))
    if a.stdout:
        sys.stdout.write(text)
        return 0
    out = a.output or os.path.join(root, "docs", "nen7510-ontwikkeldossier.md")
    nl.write_text(out, text)
    print("written %s" % os.path.relpath(out, root))
    return 0


if __name__ == "__main__":
    sys.exit(main())
