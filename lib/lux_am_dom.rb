# frozen_string_literal: true

require "json"

# Macht aus der Programmseite von luxamdom.de einen iCalendar-Feed.
module LuxAmDom
  Screening = Struct.new(:film_id, :title, :version, :minutes, :fsk, :note, :synopsis,
                         :date, :time, :hall, :ticket_url, keyword_init: true) do
    def summary
      extras = version.to_s.split("|") - ["2D"]
      extras.empty? ? title : "#{title} (#{extras.join(", ")})"
    end

    def description
      [fsk && "FSK #{fsk}", note, synopsis, ticket_url && "Tickets: #{ticket_url}"].compact.join("\n\n")
    end

    def starts_at = "#{date.delete("-")}T#{time.delete(":")}00"

    def uid
      booking = ticket_url&.slice(%r{/booking/(\d+)}, 1)
      "#{booking ? "booking-#{booking}" : "#{film_id}-#{starts_at}"}@luxamdom.de"
    end
  end

  # Liest das JSON, das die Seite als `var programm = {…};` ausliefert.
  module Programme
    Error = Class.new(StandardError)
    DEFAULT_MINUTES = 120
    EMBEDDED_JSON = /var programm = (\{.*?\});\s*(?:var |<\/script>)/m

    module_function

    def parse(html)
      json = html[EMBEDDED_JSON, 1] or raise Error, "`var programm` nicht gefunden"
      screenings = JSON.parse(json).fetch("filme").values.flat_map { screenings_of(_1) }
      raise Error, "Keine Vorstellungen gefunden" if screenings.empty?

      screenings.sort_by(&:starts_at)
    rescue JSON::ParserError, KeyError => e
      raise Error, "Unerwartete Datenstruktur: #{e.message[0, 200]}"
    end

    def screenings_of(film)
      facts = film.fetch("filmfakten")
      # Ein Termin pro Tag kommt als Hash, mehrere als Array von Hashes.
      film.dig("vorstellungen", "termine").to_h.values.flatten.map do |slot|
        Screening.new(
          film_id: facts.fetch("idf"), title: facts.fetch("titel"), version: text(facts["Versionsmarker"]),
          minutes: text(facts["laufzeit"])&.to_i || DEFAULT_MINUTES, fsk: text(facts["fsk"]),
          note: text(facts["nachtext"]), synopsis: text(facts["inhalt"]),
          date: slot.fetch("datum"), time: slot.fetch("zeit"), hall: text(slot["saal_bezeichnung"]),
          ticket_url: text(slot["link_desktop"])
        )
      end
    end

    # Fehlende Werte liefert die Seite als `{}`.
    def text(value) = (value if value.is_a?(String) && !value.strip.empty?)
  end

  # Serialisiert Vorstellungen nach RFC 5545.
  class Calendar
    ADDRESS = "Lux am Dom, Wolfgang-Kühle-Straße 1, 35576 Wetzlar"
    HEADER = <<~ICS.lines(chomp: true).freeze
      BEGIN:VCALENDAR
      VERSION:2.0
      PRODID:-//lux-am-dom-ical//DE
      CALSCALE:GREGORIAN
      METHOD:PUBLISH
      X-WR-CALNAME:Lux am Dom
      X-WR-TIMEZONE:Europe/Berlin
      REFRESH-INTERVAL;VALUE=DURATION:PT6H
      X-PUBLISHED-TTL:PT6H
      BEGIN:VTIMEZONE
      TZID:Europe/Berlin
      BEGIN:DAYLIGHT
      TZOFFSETFROM:+0100
      TZOFFSETTO:+0200
      TZNAME:CEST
      DTSTART:19700329T020000
      RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU
      END:DAYLIGHT
      BEGIN:STANDARD
      TZOFFSETFROM:+0200
      TZOFFSETTO:+0100
      TZNAME:CET
      DTSTART:19701025T030000
      RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU
      END:STANDARD
      END:VTIMEZONE
    ICS

    # Gleicher Inhalt, abgesehen vom Erzeugungszeitpunkt?
    def self.same?(*feeds) = feeds.map { _1.gsub(/^DTSTAMP:.*$/, "") }.uniq.one?

    def initialize(screenings, now: Time.now)
      @screenings = screenings
      @stamp = now.getutc.strftime("%Y%m%dT%H%M%SZ")
    end

    def to_s
      [*HEADER, *@screenings.flat_map { event(_1) }, "END:VCALENDAR"].map { "#{fold(_1)}\r\n" }.join
    end

    private

    def event(screening)
      [
        "BEGIN:VEVENT",
        "UID:#{screening.uid}",
        "DTSTAMP:#{@stamp}",
        "DTSTART;TZID=Europe/Berlin:#{screening.starts_at}",
        "DURATION:PT#{screening.minutes}M",
        "SUMMARY:#{escape(screening.summary)}",
        "LOCATION:#{escape([screening.hall, ADDRESS].compact.join(", "))}",
        "DESCRIPTION:#{escape(screening.description)}",
        *("URL:#{screening.ticket_url}" if screening.ticket_url),
        "TRANSP:TRANSPARENT", # Verfügbarkeit „frei“; Outlook liest die Zeile darunter
        "X-MICROSOFT-CDO-BUSYSTATUS:FREE",
        "END:VEVENT"
      ]
    end

    def escape(text) = text.gsub(/[\\;,]/) { "\\#{_1}" }.gsub(/\r?\n/, "\\n")

    # Höchstens 75 Bytes pro Zeile, ohne UTF-8-Zeichen zu zerschneiden.
    def fold(line)
      line.each_char.with_object([+""]) do |char, lines|
        lines << +" " if lines.last.bytesize + char.bytesize > 75
        lines.last << char
      end.join("\r\n")
    end
  end
end
