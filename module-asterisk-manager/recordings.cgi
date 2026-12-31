#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Recordings tab : settings, archive browser, cleanup

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'rec_title'}, "", undef, 1, 1);
&acl_can('recordings') || &error($text{'eacl'});

my $dir = &recordings_dir();

if ($in{'deleted'}) {
	print &ui_alert(&text('rec_deleted', &html_escape($in{'deleted'})),
			'success');
	}
if ($in{'cleaned'}) {
	print &ui_alert(&text('rec_cleaned', &html_escape($in{'cleaned'}),
			      &nice_size($in{'freed'})), 'success');
	}

# ============ Settings summary ============
print &ui_subheading($text{'rec_settings'});
print &ui_table_start($text{'rec_settings'});
print &ui_table_row($text{'rec_dir'}, &html_escape($dir).
	($dir ne '' && -d $dir ? "" : " &nbsp; ".$text{'rec_nodir'}));
my ($cnt, $total) = &recordings_stats();
print &ui_table_row($text{'rec_stats'},
	&text('rec_stats_d', $cnt, &nice_size($total)));
print &ui_table_row($text{'rec_retention'},
	$config{'recordings_days'} ne '' ? &text('rec_days', $config{'recordings_days'}) :
					   $text{'rec_retention_off'});
print &ui_table_end();

# ============ Cleanup ============
print &ui_form_start("cleanup_recordings.cgi", "post");
print &ui_table_start($text{'rec_cleanup'});
print &ui_table_row($text{'rec_retention'},
	&ui_textbox("days", $config{'recordings_days'} ne '' ?
		    $config{'recordings_days'} : 90, 5)." &nbsp; ".
		    $text{'rec_days'});
print &ui_table_end();
print &ui_form_end([ [ 'confirm', $text{'rec_cleanup_btn'} ] ]);
print "<p>".$text{'rec_cleanup_warn'},"<p>\n";
print &ui_hr();

# ============ Archive ============
print &ui_subheading($text{'rec_archive'});
my @rec = &list_recordings();
if (!@rec) {
	print "<p>",$text{'rec_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'rec_name'}, $text{'rec_date'},
				  $text{'rec_duration'}, $text{'rec_size'},
				  $text{'rec_play'}, $text{'rec_download'},
				  $text{'rec_delete'} ]);
	foreach my $r (@rec) {
		my @lt = localtime($r->[3]);
		my $date = sprintf("%04d-%02d-%02d %02d:%02d:%02d",
			$lt[5]+1900, $lt[4]+1, $lt[3], $lt[2], $lt[1], $lt[0]);
		print &ui_columns_row([
			&html_escape($r->[1]),
			$date,
			$r->[4],
			&nice_size($r->[2]),
			&ui_link("play_recording.cgi?file=".&urlize($r->[0]),
				 "&#9654; ".$text{'rec_play'},
				 undef, "target='_blank'"),
			&ui_link("download_recording.cgi?file=".&urlize($r->[0]),
				 $text{'rec_download'}),
			&ui_link("delete_recording.cgi?file=".&urlize($r->[0]),
				 $text{'rec_delete'}),
			]);
		}
	print &ui_columns_end();
	}

# ============ Dialplan snippet ============
print &ui_hr();
print &ui_subheading($text{'rec_snippet'});
print "<p>".$text{'rec_snippet_d'},"<p>\n";
print "<pre class='am_logview'>".&html_escape(&recording_dialplan_snippet()).
      "</pre>\n";
print &ui_link("dialplan.cgi", $text{'rec_open_dialplan'}),"<p>\n";

&ui_print_footer("index.cgi", $text{'index_return'});
