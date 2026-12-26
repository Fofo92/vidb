# frozen_string_literal: true

class AddEverAcquiredToRecords < ActiveRecord::Migration[8.1]
  def up
    add_column :records, :ever_acquired, :boolean

    # One-time legacy rules. Rails timestamps are UTC, cutoff is midnight in Paris.
    execute <<~SQL
      WITH parents AS (
        SELECT DISTINCT split_part(trim(both '/' FROM ancestry), '/', -1) AS parent_id
        FROM records WHERE ancestry IS NOT NULL
      ), copies AS (
        SELECT record_id, bool_or(broadcast_part_number IS NULL) AS whole,
               count(DISTINCT broadcast_part_number) AS parts,
               min(broadcast_part_number) AS first_part, max(broadcast_part_number) AS last_part
        FROM video_assets GROUP BY record_id
      ), decisions AS (
        SELECT r.id, CASE
          WHEN c.whole OR (r.broadcast_part_count > 1 AND c.first_part = 1
               AND c.last_part = r.broadcast_part_count AND c.parts = r.broadcast_part_count) THEN TRUE
          WHEN c.record_id IS NOT NULL THEN NULL
          WHEN r.is_recorded OR r.is_available THEN TRUE
          WHEN r.created_at < TIMESTAMP '2026-08-31 22:00:00' AND EXISTS (
            SELECT 1 FROM media_records mr JOIN media m ON m.id = mr.medium_id
            WHERE mr.record_id = r.id AND m.short_name = 'HD'
          ) THEN TRUE
          -- Explicitly reviewed exceptions. Never infer acquisition from viewing.
          WHEN (r.id, r.record_kind, r.french_title) IN (
            (13615, 'episode', 'Je l''aime... je l''aimais'),
            (13616, 'episode', '… Je l''aimais'),
            (22779, 'standalone_video', 'Les Aventures de Flynn Carson : Le Mystère de la lance sacrée')
          ) THEN FALSE
        END AS acquired
        FROM records r LEFT JOIN copies c ON c.record_id = r.id
        WHERE r.record_kind NOT IN ('collection', 'series', 'season')
          AND NOT EXISTS (SELECT 1 FROM parents p WHERE p.parent_id = r.id::text)
      )
      UPDATE records r SET ever_acquired = d.acquired
      FROM decisions d WHERE d.id = r.id AND d.acquired IS NOT NULL
    SQL
  end

  def down
    remove_column :records, :ever_acquired
  end
end
