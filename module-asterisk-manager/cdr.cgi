#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Call statistics (CDR) : summary, filters, records, tops

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'cdr_title'}, "", undef, 1, 1);
&acl_can('cdr') || &error($text{'eacl'});

my $source = $config{'cdr_source'} || 'csv';
my $internals = &cdr_internal_patterns();

# Default period : last 7 days
my ($sec,$min,$hour,$mday,$mon,$year) = localtime();
my $date_to = sprintf("%04d-%02d-%02d", $year+1900, $mon+1, $mday);
($sec,$min,$hour,$mday,$mon,$year) = localtime(time()-7*86400);
my $date_from = sprintf("%04d-%02d-%02d", $year+1900, $mon+1, $mday);
$date_from = $in{'date_from'} ne '' ? $in{'date_from'} : $date_from;
$date_to = $in{'date_to'} ne '' ? $in{'date_to'} : $date_to;

my %filters = ( 'date_from' => $date_from." 00:00:00",
		'date_to' => $date_to." 23:59:59",
		'number' => $in{'number'},
		'direction' => $in{'direction'},
		'disposition' => $in{'disposition'} );

# ============ Load records ============
my @recs;
my $src_label;
if ($source eq 'mysql') {
	@recs = eval { &cdr_mysql_query('', 5000) };
	if ($@) { print &ui_alert("$@", 'danger'); @recs = (); }
	$src_label = $text{'cdr_src_mysql'};
	}
else {
	if (!-f &cdr_csv_file()) {
		print &ui_alert(&text('cdr_nocsv', &html_escape(&cdr_csv_file())),
				'warning');
		}
	@recs = &parse_cdr_csv(&cdr_csv_file());
	$src_label = $text{'cdr_src_csv'};
	}
print &ui_subheading(&text('cdr_source_is', $src_label).
		     " &nbsp; ".&html_escape($source eq 'mysql' ?
		     $config{'cdr_mysql_db'} : &cdr_csv_file()));

# ============ Filters form ============
print &ui_form_start("cdr.cgi", "get");
print &ui_table_start($text{'cdr_filters'});
print &ui_table_row($text{'cdr_date_from'},
	&ui_textbox("date_from", $date_from, 12));
print &ui_table_row($text{'cdr_date_to'},
	&ui_textbox("date_to", $date_to, 12));
print &ui_table_row($text{'cdr_number'},
	&ui_textbox("number", $in{'number'}, 20).
	" &nbsp; ".$text{'cdr_number_hint'});
print &ui_table_row($text{'cdr_direction'},
	&ui_select("direction", $in{'direction'},
		[ [ '', $text{'cdr_any'} ],
		  [ 'inbound', $text{'cdr_inbound'} ],
		  [ 'outbound', $text{'cdr_outbound'} ],
		  [ 'internal', $text{'cdr_internal'} ] ]));
print &ui_table_row($text{'cdr_disposition'},
	&ui_select("disposition", $in{'disposition'},
		[ [ '', $text{'cdr_any'} ],
		  [ 'ANSWERED', $text{'cdr_answered'} ],
		  [ 'NO ANSWER', $text{'cdr_noanswer'} ],
		  [ 'BUSY', $text{'cdr_busy'} ],
		  [ 'FAILED', $text{'cdr_failed'} ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'cdr_apply'} ] ]);

# ============ Filter + summary ============
@recs = &cdr_filter(\@recs, \%filters);
my %sum = &cdr_summary(\@recs, $internals);

print &ui_subheading(&text('cdr_found', $sum{'total'}));
print <<'AMCSS';
<style>
.am_cdr_card { background:#f5f8fb; border:1px solid #dce6ef; border-radius:10px;
               padding:12px 6px; margin:4px; text-align:center; }
.am_cdr_num { font-size:200%; font-weight:bold; color:#1f618d; }
.am_cdr_lbl { font-weight:bold; }
.am_cdr_sub { font-size:85%; color:#667; }
.am_cdr_bad { color:#a33; }
.am_cdr_ok { color:#2a2; }
</style>
AMCSS
print "<table class='ui_table' width='100%'><tbody><tr class='ui_form_pair'>\n";
my @cards = (
	[ $text{'cdr_total'}, $sum{'total'}, '' ],
	[ $text{'cdr_answered'}, $sum{'answered'}, 'am_cdr_ok' ],
	[ $text{'cdr_noanswer'}, $sum{'noanswer'}, 'am_cdr_bad' ],
	[ $text{'cdr_busy'}, $sum{'busy'}, 'am_cdr_bad' ],
	[ $text{'cdr_failed'}, $sum{'failed'}, 'am_cdr_bad' ],
	);
foreach my $card (@cards) {
	print "<td class='ui_form_value' align='center' width='20%'>".
	      "<div class='am_cdr_card'>".
	      "<div class='am_cdr_num $card->[2]'>".$card->[1]."</div>".
	      "<div class='am_cdr_lbl'>".$card->[0]."</div></div></td>\n";
	}
print "</tr></tbody></table>\n";

# Talk time / wait / directions
print &ui_columns_start(
	[ $text{'cdr_talk_total'}, $text{'cdr_talk_avg'},
	  $text{'cdr_inbound'}, $text{'cdr_outbound'}, $text{'cdr_internal'} ]);
print &ui_columns_row([
	&cdr_format_duration($sum{'total_talk'}),
	&cdr_format_duration($sum{'avg_billsec'}),
	$sum{'inbound'}, $sum{'outbound'}, $sum{'internal'} ]);
print &ui_columns_end();

# ============ Hourly histogram ============
if ($sum{'total'} > 0) {
	print &ui_subheading($text{'cdr_hourly'});
	my @h = &cdr_hourly(\@recs);
	my $max = 0;
	foreach my $v (@h) { $max = $v if ($v > $max); }
	print "<table class='ui_table' width='100%'>\n";
	for(my $hh=0; $hh<24; $hh++) {
		my $bar = $max > 0 ? int($h[$hh] * 40 / $max) : 0;
		print "<tr class='ui_form_pair'>".
		      "<td class='ui_form_label'><b>".sprintf("%02d:00",$hh)."</b></td>".
		      "<td class='ui_form_value'>".
		      ($h[$hh] > 0 ? "<span style='display:inline-block;".
			"background:#1f618d;color:#fff;padding:0 6px;".
			"border-radius:3px;'>&nbsp;" x 0 . $h[$hh]." ".
			("█" x $bar)."</span>" : "0").
		      "</td></tr>\n";
	}
	print "</table>\n";
	}

# ============ Top numbers ============
if ($sum{'total'} > 0) {
	print &ui_subheading($text{'cdr_top'});
	print &ui_columns_start([ $text{'cdr_top_number'},
				  $text{'cdr_top_calls'},
				  $text{'cdr_top_talk'} ]);
	foreach my $row (&cdr_top(\@recs, 'src', 10)) {
		print &ui_columns_row([ $row->[0], $row->[1],
			&cdr_format_duration($row->[2]) ]);
		}
	print &ui_columns_end();
	}

# ============ Records table ============
if ($sum{'total'} > 0) {
	print &ui_subheading(&text('cdr_records', scalar(@recs) > 500 ?
				   500 : scalar(@recs)));
	print &ui_columns_start(
		[ $text{'cdr_start'}, $text{'cdr_src'}, $text{'cdr_dst'},
		  $text{'cdr_context'}, $text{'cdr_wait'}, $text{'cdr_talk'},
		  $text{'cdr_status'} ], undef, undef, undef, undef, 1);
	my $shown = 0;
	foreach my $r (@recs) {
		last if ($shown++ >= 500);
		my $wait = $r->{'duration'} - $r->{'billsec'};
		my $disp = $r->{'disposition'};
		my $dispcls = $disp eq 'ANSWERED' ? 'am_cdr_ok' : 'am_cdr_bad';
		print &ui_columns_row([
			$r->{'start'},
			$r->{'src'}, $r->{'dst'},
			$r->{'dcontext'},
			&cdr_format_duration($wait),
			&cdr_format_duration($r->{'billsec'}),
			"<span class='".$dispcls."'>".&html_escape($disp).
			"</span>" ]);
		}
	print &ui_columns_end();
	print "<p>".&text('cdr_showing', $shown, $sum{'total'})," &nbsp; ".
	      &ui_link("cdr_export.cgi?date_from=".&urlize($date_from).
		       "&date_to=".&urlize($date_to).
		       "&number=".&urlize($in{'number'}).
		       "&direction=".&urlize($in{'direction'}).
		       "&disposition=".&urlize($in{'disposition'}),
		       $text{'cdr_export'}),"<p>\n";
	}

&ui_print_footer("index.cgi", $text{'index_return'});
