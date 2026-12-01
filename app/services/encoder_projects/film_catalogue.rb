require 'uri'

module EncoderProjects
  class FilmCatalogue
    def initialize(wikipedia: WikipediaClient.new, parser: WikipediaFilm.new, tmdb: nil, senscritique: nil)
      @wikipedia = wikipedia
      @parser = parser
      @tmdb = tmdb
      @senscritique = senscritique
    end

    attr_reader :warnings

    def self.tmdb_movie_url(value)
      id = value.to_s.strip[%r{\Ahttps://(?:www\.)?themoviedb\.org/movie/([1-9]\d*)(?:[-/?#].*)?\z}i, 1]
      "https://www.themoviedb.org/movie/#{id}" if id
    end

    def call(query)
      @warnings = []
      title = normalized_query(query)
      raise ArgumentError, 'Titre ou lien limité à 300 caractères' unless title.present? && title.bytesize <= 300
      return tmdb_id(title) ? SynopsisPreference.call([movie(tmdb_id(title))]) : [] if title.start_with?('https://www.themoviedb.org/')

      return SynopsisPreference.call(senscritique_films(title)) if title.match?(%r{\Ahttps://(?:www\.)?senscritique\.com/}i)

      films = wikipedia_films(title)
      proposals = films + other_films(title, films)
      FilmProposalGrouping.call(SynopsisPreference.call(CatalogueRuntime.enrich(proposals)))
    end

    private

    def normalized_query(query)
      self.class.tmdb_movie_url(query) || query.to_s.strip
    end

    def other_films(title, films)
      wikipedia_title = films.first&.fetch('french_title', nil).presence
      proposals = title.start_with?('https://fr.wikipedia.org/wiki/') ? [] : tmdb_synopses(title)
      proposals = tmdb_synopses(wikipedia_title) if proposals.empty? && wikipedia_title && wikipedia_title != title
      proposals.presence || senscritique_films(title)
    end

    def senscritique
      @senscritique ||= SenscritiqueCatalogue.new
    end

    def senscritique_films(title)
      proposals = senscritique.call(title)
      @warnings.concat(senscritique.warnings)
      proposals
    end

    def wikipedia_films(title)
      prefix = 'https://fr.wikipedia.org/wiki/'
      titles = wikipedia_titles(title, prefix)
      titles.filter_map { |name| @parser.call(@wikipedia.page(name)) }.uniq { |film| film.fetch('source').fetch('url') }
    rescue IOError, SystemCallError, Timeout::Error, JSON::ParserError, KeyError, ArgumentError
      []
    end

    def wikipedia_titles(title, prefix)
      return [URI.decode_www_form_component(title.delete_prefix(prefix))] if title.start_with?(prefix)

      titles = @wikipedia.search(title)
      exact = titles.find { |name| name.casecmp?(title) }
      exact ? [exact] : titles
    end

    def tmdb
      @tmdb ||= CatalogEnrichment::TmdbFilmClient.new(cache_dir: Rails.root.join('tmp/encoder-film-search'))
    end

    def tmdb_id(title)
      title[%r{\Ahttps://www\.themoviedb\.org/movie/([1-9]\d*)(?:[-/?].*)?\z}, 1]&.to_i
    end

    def tmdb_synopses(title)
      tmdb_films(title)
    rescue CatalogEnrichment::TmdbClient::Error, IOError, SystemCallError, Timeout::Error, JSON::ParserError,
           ArgumentError
      []
    end

    def tmdb_films(title)
      rows = tmdb.search(title: title).fetch('results').uniq { |entry| entry.fetch('id').to_s }
      rows.first(3).map { |entry| movie(entry.fetch('id')) }
    end

    def movie(id)
      data = tmdb.movie(id: id)
      data = CatalogEnrichment::FilmReleaseReference.new.call(movie: data, release_dates: tmdb.release_dates(id: id))
      { 'french_title' => data.fetch('title'), 'original_title' => data['original_title'].to_s,
        'year' => data['release_date']&.first(4)&.to_i, 'reference_runtime_minutes' => data['runtime'],
        'genres_text' => data.fetch('genres', []).pluck('name').join(', '),
        'original_language' => data['original_language'].presence,
        'tmdb_genres' => data.fetch('genres', []).pluck('name'),
        'country_codes' => data.fetch('production_countries', []).map { |item| item['iso_3166_1'] },
        'poster_path' => data['poster_path'], 'abstract' => data['overview'].to_s,
        'record_kind' => 'standalone_video', 'source' => tmdb_source(data) }
    end

    def tmdb_source(data)
      { 'provider' => 'tmdb', 'tmdb_movie_id' => data.fetch('id'),
        'url' => "https://www.themoviedb.org/movie/#{data.fetch('id')}",
        'release_reference' => data.fetch('_vidb_release_evidence'), 'observed_at' => Time.current.iso8601 }
    end
  end
end
