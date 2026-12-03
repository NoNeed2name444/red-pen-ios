# The skeleton's sculpts

One file per shape of the skeleton, `<shape>.json`, sculpted by hand from clay with clay.py, using only Gray's 1918
plates and text and the textbook proportions in landmarks.py (plan.md F12, S4). The owner, 3 Dec: "build the entire
206 bone skeleton from clay at once not bone by bone".

- A sculpt is a clay.py sculpt in body millimetres (x to the body's left, y up from the soles, z forward), where the
  armature (`../skeleton/armature.json`) puts the bone. A paired bone is sculpted once, as the left, and the right is
  its mirror; a midline bone is sculpted whole.
- The whole skeleton goes one pass at a time: clay, then fill1 to fill3, detail1 to detail4, paint1 and paint2. Each
  pass is sculpted region by region, the regions side by side. A round adds exactly one pass to every shape of its
  region and never changes an earlier one (it may only mark one undone).
- skeleton_clay.py puts the 206 bones together from these files, finds where two bones run into each other, and
  draws the whole skeleton's 24-view turn after each pass.

| Region | Shapes |
| --- | --- |
| head | frontal, parietal, occipital, temporal, sphenoid, ethmoid, malleus, incus, stapes |
| face | mandible, vomer, hyoid, maxilla, zygomatic, nasal, lacrimal, palatine, inferior_concha |
| spine-upper | c1 to c7, t1 to t12 |
| trunk-low-leg | l1 to l5, sacrum, coccyx, hip_bone, femur, patella, tibia, fibula |
| thorax | sternum, rib1 to rib12 |
| arm | clavicle, scapula, humerus, radius, ulna |
| carpus | scaphoid, lunate, triquetral, pisiform, trapezium, trapezoid, capitate, hamate, mc1 to mc5 |
| fingers | hand_pp1 to hand_pp5, hand_mp2 to hand_mp5, hand_dp1 to hand_dp5 |
| tarsus | calcaneus, talus, navicular, cuboid, the three cuneiforms, mt1 to mt5 |
| toes | foot_pp1 to foot_pp5, foot_mp2 to foot_mp5, foot_dp1 to foot_dp5 |
