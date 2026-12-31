#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Conferences tab : list, live status, create

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'conf_title'}, "", undef, 1, 1);
&acl_can('conferences') || &error($text{'eacl'});

my $file = &confbridge_file();
print &ui_subheading(&html_escape($file));
if (!-f $file) {
	print &ui_alert(&text('logs_efile', &html_escape($file)), 'warning');
	}

if ($in{'saved'}) {
	print &ui_alert(&text('conf_saved', &html_escape($in{'saved'})),
			'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('conf_deleted', &html_escape($in{'deleted'})),
			'success');
	}
if ($in{'locked'}) {
	print &ui_alert(&text('conf_locked', &html_escape($in{'locked'})),
			'success');
	}
if ($in{'unlocked'}) {
	print &ui_alert(&text('conf_unlocked', &html_escape($in{'unlocked'})),
			'success');
	}

# ============ Configured conferences ============
print &ui_subheading($text{'conf_list'});
my @confs = &list_conferences();
print &text('conf_count', scalar(@confs)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_conference.cgi", $text{'conf_add'}, "");
print &ui_buttons_end();

if (!@confs) {
	print "<p>",$text{'conf_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'conf_name'}, $text{'conf_number'},
				  $text{'conf_max'}, $text{'conf_pin'},
				  $text{'conf_record'}, $text{'conf_announce'},
				  "", "", "" ]);
	foreach my $c (@confs) {
		print &ui_columns_row([
			&ui_link("edit_conference.cgi?name=".&urlize($c->{'name'}),
				 $c->{'name'}),
			$c->{'number'},
			$c->{'max_members'},
			$c->{'pin'} ? $text{'yes'} : $text{'no'},
			$c->{'record'} =~ /^yes$/i ? $text{'yes'} : $text{'no'},
			$c->{'announce'} ? $text{'yes'} : $text{'no'},
			&ui_link("edit_conference.cgi?name=".&urlize($c->{'name'}),
				 $text{'edit'}),
			&ui_link("delete_conference.cgi?name=".&urlize($c->{'name'}),
				 $text{'del'}),
			&ui_link("delete_conference.cgi?name=".&urlize($c->{'name'}).
				 "&noplan=1", $text{'conf_keepplan'}),
			]);
		}
	print &ui_columns_end();
	print "<p>".$text{'conf_dial_hint'},"<p>\n";
	}

print &ui_hr();

# ============ Live conferences ============
print &ui_subheading($text{'conf_live'});
my $live = &confbridge_live_list_confs();
if ($live ne '') {
	print "<pre class='am_logview'>".&html_escape($live)."</pre>\n";
	my $detail = &confbridge_live_list();
	print "<pre class='am_logview'>".&html_escape($detail)."</pre>\n";
	# live participants for kick/mute: parse first conference listing
	}
else {
	print "<p>",$text{'conf_nolive'},"<p>\n";
	}

print &ui_form_start("live_conference.cgi", "post");
print &ui_table_start($text{'conf_manage'});
print &ui_table_row($text{'conf_manage_name'},
	&ui_textbox("name", "", 20));
print &ui_table_row($text{'conf_manage_action'},
	&ui_select("action", "lock",
		[ [ 'lock', $text{'conf_lock'} ],
		  [ 'unlock', $text{'conf_unlock'} ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'sec_manual_apply'} ] ]);

print &ui_form_start("live_conference.cgi", "post");
print &ui_table_start($text{'conf_kick_mute'});
print &ui_table_row($text{'conf_manage_name'},
	&ui_textbox("name2", "", 20));
print &ui_table_row($text{'conf_channel'},
	&ui_textbox("channel", "", 30));
print &ui_table_row($text{'conf_manage_action'},
	&ui_select("action2", "kick",
		[ [ 'kick', $text{'conf_kick'} ],
		  [ 'mute', $text{'conf_mute'} ],
		  [ 'unmute', $text{'conf_unmute'} ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'sec_manual_apply'} ] ]);

&ui_print_footer("index.cgi", $text{'index_return'});
