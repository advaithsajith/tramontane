# Stage 2 — The Sea (preliminary outline, 2026-12-02)

A first sketch to agree on before building. It follows design.md section 11. Each item says what it is and how big it is.

## Story: Bernat's letters
The princess said the King's seneschal, Bernat de Sauve, writes to Barcelona by sea through this port. Stage 2 follows the letters.
1. **The harbour-master's ledger:** find which ship carries Bernat's post. Use stealth or bribery in the port.
2. **Your first ship:** buy, win or steal a small cog. This is the sailing tutorial.
3. **Marseille:** a bigger port with a guild of merchants. Bernat's agent works there.
4. **Collioure:** a smugglers' harbour under Aragon. The letters change hands here.
5. **The intercept:** a sea fight or boarding action that seizes the letters, proving the forgery. This ends Stage 2. Stage 3 (the beasts and the march on the capital) starts with the proof in hand.

## Systems (biggest first)
- **Sailing (large):** a cog steered by wind and sail. Wind comes from the tramontane and the mistral, so the name finally pays off. Third-person ship camera, sail trim, rudder, and anchoring at ports. The sea is a water shader with waves; the coast is low-poly land at a distance.
- **Sea map (medium):** three ports joined by open water. The player sails in real time, and a "make way" button speeds it up so a crossing takes about 2-3 minutes.
- **Trade (medium):** salt, wine, cloth, olive oil and spice, with prices per port that drift over time and react to what you sell. A merchant screen and a cargo hold sized by the ship.
- **Ports (medium each):** Marseille and Collioure as smaller areas than Aigues-Mortes, reusing the village kit, the walls and the townsfolk.
- **Sea encounters (medium):** pirates and crown patrols. Boarding uses the existing sword fighting on deck; wanted ships get chased, just as on land.
- **Ship upgrades (small):** hull, sails, hold and crew, bought with trade money.

## Build order (each one a playable step)
1. Water and a ship you can sail around Aigues-Mortes' lagoon.
2. The second port (Marseille) and sailing between the two.
3. Trade between the two ports.
4. Collioure, pirates and boarding.
5. The Bernat story quests, then upgrades and polish.

## Open questions for the owner
- Should the player keep the same horse and character? (The plan assumes yes, with the save carrying forward.)
- Should sailing feel arcade-like or realistic (tacking against the wind)?
- Should Stage 2 ship as one update, or each step above as its own beta?
