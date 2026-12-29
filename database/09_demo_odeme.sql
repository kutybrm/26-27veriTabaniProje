ALTER TABLE rezervasyon ADD COLUMN IF NOT EXISTS odemesonu timestamptz;
ALTER TABLE rezervasyon ADD COLUMN IF NOT EXISTS odemeteklifi numeric(12,2);
CREATE INDEX IF NOT EXISTS bekleyen_odeme ON rezervasyon(odemesonu) WHERE odemesonu IS NOT NULL;

CREATE TABLE IF NOT EXISTS demo_odeme (
    rezervasyonid integer PRIMARY KEY REFERENCES rezervasyon,
    tutar numeric(12,2) NOT NULL CHECK (tutar > 0),
    tarih timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    iade numeric(12,2) NOT NULL DEFAULT 0 CHECK (iade BETWEEN 0 AND tutar),
    iadetarihi timestamp,
    CHECK ((iade = 0) = (iadetarihi IS NULL))
);
