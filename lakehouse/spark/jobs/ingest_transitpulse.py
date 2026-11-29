"""Stub: batch ingest TransitPulse trips into Iceberg from JSONL seeds."""


def main() -> None:
    print("Stub: read data/seeds/transitpulse/trips.jsonl -> iceberg table transitpulse.trips")
    print("Use Spark DataFrameWriterToV2 / CREATE TABLE ... USING iceberg in phase 2")


if __name__ == "__main__":
    main()
