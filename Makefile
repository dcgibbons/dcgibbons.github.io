BUNDLE := /opt/homebrew/opt/ruby@3.3/bin/bundle

build:
	$(BUNDLE) exec jekyll build

serve:
	$(BUNDLE) exec jekyll serve --livereload

clean:
	-rm -fr *~ _site
