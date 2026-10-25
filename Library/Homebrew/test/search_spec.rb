# frozen_string_literal: true

require "search"
require "descriptions"
require "cmd/desc"
require "cask/cask_loader"

RSpec.describe Homebrew::Search do
  describe "#query_regexp" do
    it "correctly parses a regex query" do
      expect(described_class.query_regexp("/^query$/")).to eq(/^query$/)
    end

    it "returns the original string if it is not a regex query" do
      expect(described_class.query_regexp("query")).to eq("query")
    end

    it "raises an error if the query is an invalid regex" do
      expect { described_class.query_regexp("/+/") }.to raise_error(/not a valid regex/)
    end
  end

  describe "#search" do
    let(:collection) { ["with-dashes", "with@alpha", "with+plus"] }

    context "when given a block" do
      let(:collection) { [["with-dashes", "withdashes"]] }

      it "searches by the selected argument" do
        expect(described_class.search(collection, /withdashes/) { |_, short_name| short_name }).not_to be_empty
        expect(described_class.search(collection, /withdashes/) { |long_name, _| long_name }).to be_empty
      end
    end

    context "when given a regex" do
      it "does not simplify strings" do
        expect(described_class.search(collection, /with-dashes/)).to eq ["with-dashes"]
      end
    end

    context "when given a string" do
      it "simplifies both the query and searched strings" do
        expect(described_class.search(collection, "with dashes")).to eq ["with-dashes"]
      end

      it "does not simplify strings with @ and + characters" do
        expect(described_class.search(collection, "with@alpha")).to eq ["with@alpha"]
        expect(described_class.search(collection, "with+plus")).to eq ["with+plus"]
      end
    end

    context "when searching a Hash" do
      let(:collection) { { "foo" => "bar" } }

      it "returns a Hash" do
        expect(described_class.search(collection, "foo")).to eq "foo" => "bar"
      end

      context "with a nil value" do
        let(:collection) { { "foo" => nil } }

        it "does not raise an error" do
          expect(described_class.search(collection, "foo")).to eq "foo" => nil
        end
      end
    end
  end

  describe "#search_formulae" do
    it "filters formula names, aliases and fuzzy matches without a platform bottle" do
      formula_name = "homebrew/core/query-formula"
      alias_name = "homebrew/core/query-alias"
      fuzzy_name = "user/tap/query-fuzzy"
      formula = instance_double(Formula, full_name: formula_name, name: "query-formula",
                                        bottle_tag?: true, valid_platform?: true, any_version_installed?: false)
      alias_formula = instance_double(Formula, full_name: "homebrew/core/query-canonical", bottle_tag?: false,
                                                        valid_platform?: true, any_version_installed?: false)
      fuzzy_formula = instance_double(Formula, full_name: fuzzy_name, bottle_tag?: true,
                                               valid_platform?: true, any_version_installed?: false)

      allow(Formula).to receive_messages(full_names: [formula_name], alias_full_names: [alias_name],
                                         fuzzy_search: [fuzzy_name])
      allow(Formulary).to receive(:factory).with(formula_name).and_return(formula)
      allow(Formulary).to receive(:factory).with(alias_name).and_return(alias_formula)
      allow(Formulary).to receive(:factory).with(fuzzy_name).and_return(fuzzy_formula)

      expect(described_class.search_formulae("query")).to eq([formula_name, fuzzy_name])
    end

    it "filters an exact tap-qualified formula without a platform bottle" do
      formula = instance_double(Formula, name: "query-formula", bottle_tag?: false)
      allow(Formulary).to receive(:factory).with("user/tap/query-formula").and_return(formula)

      expect(described_class.search_formulae("user/tap/query-formula")).to be_empty
    end
  end

  describe "#search_descriptions" do
    let(:args) { Homebrew::Cmd::Desc.new(["min_arg_placeholder"]).args }

    context "with api" do
      let(:api_formulae) do
        { "testball" => { "desc" => "Some test" } }
      end

      let(:api_casks) do
        { "testball" => { "desc" => "Some test", "name" => ["Test Ball"] } }
      end

      before do
        ENV.delete("HOMEBREW_NO_INSTALL_FROM_API")
        allow(Homebrew::API::Formula).to receive(:all_formulae).and_return(api_formulae)
        allow(Homebrew::API::Cask).to receive(:all_casks).and_return(api_casks)
      end

      it "searches formula descriptions" do
        expect { described_class.search_descriptions(described_class.query_regexp("some"), args) }
          .to output(/testball: Some test/).to_stdout
      end

      it "searches cask descriptions", :needs_macos do
        expect { described_class.search_descriptions(described_class.query_regexp("ball"), args) }
          .to output(/testball: \(Test Ball\) Some test/).to_stdout
          .and not_to_output(/testball: Some test/).to_stdout
      end
    end

    context "without the API" do
      let(:local_formula) do
        instance_double(Formula, full_name: "homebrew/core/testball", desc: "Pinned Formula", bottle_tag?: true,
                                valid_platform?: true)
      end
      let(:local_cask) do
        instance_double(Cask::Cask, full_name: "homebrew/cask/testball", name: ["Local Cask"], desc: "Latest Cask")
      end

      before do
        allow(Homebrew::EnvConfig).to receive_messages(no_install_from_api?: true, eval_all?: false)
        allow(CoreTap.instance).to receive(:formula_names).and_return(["testball"])
        allow(CoreCaskTap.instance).to receive(:cask_tokens).and_return(["testball"])
        allow(Formulary).to receive(:factory).with("homebrew/core/testball").and_return(local_formula)
        allow(Cask::CaskLoader).to receive(:load).with("homebrew/cask/testball").and_return(local_cask)
      end

      it "searches descriptions from the pinned Formula tap" do
        formula_args = Homebrew::Cmd::Desc.new(["--formula", "min_arg_placeholder"]).args

        expect { described_class.search_descriptions("pinned", formula_args) }
          .to output(/testball: Pinned Formula/).to_stdout
      end

      it "searches descriptions from the local Cask tap" do
        cask_args = Homebrew::Cmd::Desc.new(["--cask", "min_arg_placeholder"]).args

        expect { described_class.search_descriptions("latest", cask_args) }
          .to output(/testball: \(Local Cask\) Latest Cask/).to_stdout
      end
    end
  end
end
