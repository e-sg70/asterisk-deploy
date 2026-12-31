#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Abonent groups : CRUD, import ranges, export

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'groups_title'}, "", undef, 1, 1);
&acl_can('conferences') || &error($text{'eacl'});

if ($in{'create'} && $in{'name'} ne '' && $in{'members'} ne '') {
	&groups_save($in{'name'}, [ split(/[\s,]+/, $in{'members'}) ]);
	&redirect("groups.cgi?saved=".&urlize($in{'name'}));
	}
if ($in{'delete'} && $in{'name'} ne '') {
	&groups_delete($in{'name'});
	&redirect("groups.cgi?deleted=".&urlize($in{'name'}));
	}
if ($in{'export'}) {
	my $csv_path = &groups_export_csv();
	if ($csv_path && -f $csv_path) {
		print "Content-type: text/csv; charset=utf-8\n";
		print "Content-Disposition: attachment; filename=groups.csv\n\n";
		open(my $fh, "<", $csv_path);
		print while <$fh>;
		close($fh);
		exit;
		}
	}

if ($in{'saved'}) {
	print &ui_alert(&text('groups_saved', &html_escape($in{'saved'})), 'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('groups_deleted', &html_escape($in{'deleted'})), 'success');
	}

my @groups = &groups_list();

print &ui_subheading(&text('groups_count', scalar(@groups)));
print &ui_columns_start(
	[ $text{'groups_name'}, $text{'groups_count_col'}, $text{'groups_members'}, "" ]);
foreach my $g (sort { $a->{'name'} cmp $b->{'name'} } @groups) {
	my $members = join(", ", @{$g->{'members'} || []});
	print &ui_columns_row([
		&html_escape($g->{'name'}),
		scalar(@{$g->{'members'} || []}),
		&html_escape($members),
		&ui_link("groups.cgi?delete=1&name=".&urlize($g->{'name'}),
			 $text{'groups_delone'}),
		]);
	}
print &ui_columns_end();
print "<p>",$text{'groups_none'},"</p>\n" if (!@groups);

# Create form
print &ui_subheading($text{'groups_create'});
print &ui_form_start("groups.cgi", "post");
print &ui_hidden("create", "1");
print &ui_table_start();
print &ui_table_row($text{'groups_name'}, &ui_textbox("name", "", 30));
print &ui_table_row($text{'groups_members'},
	&ui_textarea("members", "", 4, 60).
	"<br><small>".$text{'groups_members_hint'}."</small>");
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'groups_create_btn'} ] ]);

&ui_print_footer("list_conferences.cgi", $text{'conf_return'});
