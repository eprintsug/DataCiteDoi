use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../lib/plugins";

# Exercise the exporter and generate_doi without loading EPrints or HTTP clients.
BEGIN {
    package EPrints::Plugin::Export::Feed;
    sub new { my( $class, %opts ) = @_; return bless \%opts, $class }
    $INC{$_} = __FILE__ for qw(EPrints/Plugin/Export/Feed.pm LWP/UserAgent.pm JSON.pm);
}
use EPrints::Plugin::Export::DataCiteXML ();

{
    package Local::Record;
    sub id { $_[0]->{id} }
    sub get_dataset_id { $_[0]->{dataset} }
    sub get_eprint { $_[0]->{parent} }
    sub get_value {
        my( $self, $field ) = @_;
        die "No field specified" unless defined $field && length $field;
        return $self->{values}->{$field};
    }
}

{
    package Local::Repository;
    sub get_conf { $_[0]->{config}->{$_[1]}->{$_[2]} }
    sub can_call { 0 }

    # Record the value passed to the XML API for the identifier element.
    sub xml { $_[0] }
    sub create_element { $_[0] }
    sub create_data_element { return [ $_[1], $_[2] ] }
    sub appendChild { $_[0]->{identifier} = $_[1]->[1] if $_[1]->[0] eq 'identifier' }
    sub to_string { '' }
}

my $config = {
    prefix => '10.1234', repoid => 'test', delimiters => [ '/', '.' ],
    eprintdoifield => 'article_doi', documentdoifield => 'file_doi',
};
my $repo = bless { config => { datacitedoi => $config } }, 'Local::Repository';
my $plugin = EPrints::Plugin::Export::DataCiteXML->new( repository => $repo );
my $eprint = bless {
    dataset => 'eprint', id => 12,
    values => { article_doi => '10.1234/article', id_number => 'other-id' },
}, 'Local::Record';
my $document = bless {
    dataset => 'document', id => 34, parent => $eprint,
    values => { file_doi => '10.1234/file', id_number => 'other-file-id' },
}, 'Local::Record';

sub identifier {
    delete $repo->{identifier};
    $plugin->output_dataobj( @_ );
    return $repo->{identifier};
}

is( identifier( $eprint ), '10.1234/article', 'uses the configured eprint field' );
is( identifier( $document ), '10.1234/file', 'uses the document field on the document' );
is( identifier( $eprint, doi => '10.1234/explicit' ), '10.1234/explicit', 'explicit DOI takes priority' );

$config->{eprintdoifield} = 'id_number';
$eprint->{values}->{id_number} = '10.1234/default';
is( identifier( $eprint ), '10.1234/default', 'default field still works' );
delete $config->{documentdoifield};
is( identifier( $document ), '10.1234/test.12.34', 'generates a DOI when no field is configured' );
$config->{eprintdoifield} = 'unused';
is( identifier( $eprint ), '10.1234/test.12', 'generates a DOI when the configured field is unset' );
$config->{eprintdoifield} = '';
is( identifier( $eprint ), '10.1234/test.12', 'does not look up a blank field name' );

done_testing();
