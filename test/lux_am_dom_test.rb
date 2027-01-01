# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/lux_am_dom"

module LuxAmDom
  FIXTURE = File.read(File.join(__dir__, "fixtures/programm.html"), encoding: "UTF-8")

  class ProgrammeTest < Minitest::Test
    def setup = @screenings = Programme.parse(FIXTURE)

    def test_sorts_all_screenings_including_several_per_day
      assert_equal ["2027-01-02 13:00", "2027-01-02 15:15", "2027-01-04 20:15"],
                   @screenings.map { "#{_1.date} #{_1.time}" }
    end

    def test_marks_only_noteworthy_versions_in_title
      assert_equal ["Das Neinhorn", "Dune: Part Three (OmU)"], @screenings.map(&:summary).uniq
    end

    def test_uid_follows_the_booking_so_that_rescheduling_updates_the_event
      assert_equal "booking-11860@luxamdom.de", @screenings.last.uid
    end

    def test_uid_without_booking_falls_back_to_film_and_time
      assert_equal "2-20270102T151500@luxamdom.de", @screenings[1].uid
    end

    def test_empty_objects_are_treated_as_missing
      assert_nil @screenings[1].ticket_url
      assert_equal Programme::DEFAULT_MINUTES, @screenings[1].minutes
      assert_equal "FSK 0", @screenings[1].description
    end

    def test_raises_when_the_page_structure_changes
      assert_raises(Programme::Error) { Programme.parse("<html></html>") }
      assert_raises(Programme::Error) { Programme.parse('var programm = {"filme":{}}; var x') }
    end
  end

  class CalendarTest < Minitest::Test
    def setup
      @ics = Calendar.new(Programme.parse(FIXTURE), now: Time.utc(2026, 12, 30, 12)).to_s
      @unfolded = @ics.gsub("\r\n ", "")
    end

    def test_event_has_local_start_and_duration
      assert_includes @unfolded, "DTSTART;TZID=Europe/Berlin:20270104T201500\r\nDURATION:PT150M\r\n"
    end

    def test_events_do_not_block_availability
      assert_equal 3, @unfolded.scan("\r\nTRANSP:TRANSPARENT\r\nX-MICROSOFT-CDO-BUSYSTATUS:FREE\r\n").size
    end

    def test_escapes_text
      assert_includes @unfolded, 'Original\; mit Untertiteln\,\nenglisch.'
    end

    def test_lines_are_crlf_terminated_valid_utf8_and_at_most_75_bytes
      lines = @ics.split("\r\n")
      assert lines.all? { _1.bytesize <= 75 && _1.valid_encoding? && !_1.include?("\n") }
      assert @ics.end_with?("END:VCALENDAR\r\n")
    end

    def test_ignores_timestamp_when_comparing
      later = Calendar.new(Programme.parse(FIXTURE), now: Time.utc(2027, 1, 1)).to_s
      refute_equal @ics, later
      assert Calendar.same?(@ics, later)
      refute Calendar.same?(@ics, later.sub("201500", "203000"))
    end
  end
end
