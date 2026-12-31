#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Export filtered CDR records as CSV

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('cdr') || &error($text{'eacl'});

my $source = $config{'cdr_source'} || 'csv';
my @recs;
if ($source eq 'mysql') {
	@recs = eval { &cdr_mysql_query('', 20000) };
	@recs = () if ($@);
	}
else {
	@recs = &parse_cdr_csv(&cdr_csv_file());
	}
my %filters = ( 'date_from' => $in{'date_from'} ne '' ?
			$in{'date_from'}." 00:00:00" : '',
		'date_to' => $in{'date_to'} ne '' ?
			$in{'date_to'}." 23:59:59" : '',
		'number' => $in{'number'},
		'direction' => $in{'direction'},
		'disposition' => $in{'disposition'} );
@recs = &cdr_filter(\@recs, \%filters);

print "Content-Type: text/csv; Charset=UTF-8\n";
print "Content-Disposition: attachment; filename=cdr_export.csv\n\n";
print "start,answer,end,src,dst,context,channel,dstchannel,duration,".
      "billsec,disposition,uniqueid\n";
foreach my $r (@recs) {
	my @f = ( $r->{'start'}, $r->{'answer'}, $r->{'end'},
		  $r->{'src'}, $r->{'dst'}, $r->{'dcontext'},
		  $r->{'channel'}, $r->{'dstchannel'}, $r->{'duration'},
		  $r->{'billsec'}, $r->{'disposition'}, $r->{'uniqueid'} );
	foreach my $v (@f) { $v =~ s/"/""/g; $v = '"'.$v.'"'; }
	print join(",", @f),"\n";
	}
