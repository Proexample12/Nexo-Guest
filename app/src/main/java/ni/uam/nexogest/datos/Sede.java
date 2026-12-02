package ni.uam.nexogest.datos;

/** Sedes del negocio y la base que atiende a cada una (mismos SedeId que cat.Sede). */
public enum Sede {
    CENTRAL(1, "central", "Nexo_Central", "Sucursal Central"),
    NORTE(2, "norte", "Nexo_Norte", "Sucursal Norte"),
    SUR(3, "sur", "Nexo_Sur", "Sucursal Sur"),
    ESTE(4, "este", "Nexo_Este", "Sucursal Este"),
    ALMACEN(8, "corp", "Nexo_Corporativa", "Almacén Central"),
    CORPORATIVO(9, "corp", "Nexo_Corporativa", "Dirección Corporativa");

    private final int id;
    private final String clave;
    private final String base;
    private final String nombre;

    Sede(int id, String clave, String base, String nombre) {
        this.id = id;
        this.clave = clave;
        this.base = base;
        this.nombre = nombre;
    }

    public int getId() { return id; }
    /** Clave del pool de conexiones: central, norte, sur, este o corp. */
    public String getClave() { return clave; }
    public String getBase() { return base; }
    public String getNombre() { return nombre; }
    public boolean esSucursal() { return id >= 1 && id <= 4; }

    public static Sede porId(int id) {
        for (Sede s : values()) {
            if (s.id == id) return s;
        }
        throw new IllegalArgumentException("SedeId desconocido: " + id);
    }

    public static Sede[] sucursales() {
        return new Sede[] {CENTRAL, NORTE, SUR, ESTE};
    }
}
