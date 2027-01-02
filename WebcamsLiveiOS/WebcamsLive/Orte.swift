extension Ort {
    /// Reihenfolge wie im Umschalter; ein gemeinsamer Knopf steht dort, wo sein erster Ort steht.
    /// Neue Orte hinten anfügen, sonst verschieben sich die Tastenkürzel ⌘1 bis ⌘9.
    static let alle: [Ort] = bisher + neu

    private static let bisher: [Ort] = [.harz, .berlin, .ostsee, .berchtesgaden, .wagrain, .toronto, .niagara, .kingston, .ottawa,
                              .hamburg, .muenchen, .paris, .london, .dortmund,
                              .bodensee, .eifel]

    /// New York sendet nur über YouTube, das es auf dem Apple TV nicht gibt; der Ort wäre dort leer.
    private static var neu: [Ort] {
        #if os(tvOS)
        [.schwarzwald, .ostfriesland, .bordeaux, .nuernberg, .prag, .suedtirol, .koeln, .zugspitze]
        #else
        [.schwarzwald, .ostfriesland, .newyork, .bordeaux, .nuernberg, .prag, .suedtirol, .koeln, .zugspitze]
        #endif
    }
}
